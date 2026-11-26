#!/usr/bin/env bash
# Read support is descriptive, not a reference-free correctness or novelty test.
set -euo pipefail
root="${1:?RUN_ROOT required}"
out="$root/results/ua202013-comparison/read-support"
mkdir -p "$out"
[[ ! -e "$out/COMPLETE" ]] || exit 0
cd "$out"
fasta="$root/inputs/UA202013.targetasm.nuclear.fasta.gz"
reads="$root/inputs/UA202013.fastq.gz"
image="$root/tools/samtools-1.23.1.img"
st() { apptainer exec --bind "$root:$root" "$image" samtools "$@"; }
st --version > samtools.version.txt
sha256sum "$fasta" "$reads" "$image" "$root/tools/minimap2" > input-tool.sha256
[[ "$(sha256sum "$reads" | cut -d' ' -f1)" == d5f4b8d3c04a0f4db4e282f4cc52b9b1a39548bd04212aa5738359d905a4adfc ]]
"$root/tools/minimap2" -ax map-hifi --secondary=no -t 16 "$fasta" "$reads" 2> mapping.log \
    | st view -u -F 0x900 - \
    | st sort -@ 7 -m 1G -o primary.bam -
st index -@ 8 primary.bam
st flagstat -@ 8 primary.bam > primary.flagstat.txt
for mapq in 0 20; do
    st coverage -q "$mapq" -Q 0 primary.bam > "contig-coverage.mapq${mapq}.tsv"
done
python3 - "$root" <<'PY'
import csv,sys,pathlib,importlib.util
root=pathlib.Path(sys.argv[1])
with open(root/'results/ua202013-comparison/asm5.paired/query_unaligned_regions.tsv') as f, open('regions.bed','w') as out:
    for r in csv.DictReader(f,delimiter='\t'):
        out.write('\t'.join(r[k] for k in ('contig','start0','end0'))+'\n')
spec=importlib.util.spec_from_file_location('common',root/'code/summarize-assembly-alignment.py')
common=importlib.util.module_from_spec(spec);spec.loader.exec_module(common)
seqs=common.fasta(root/'inputs/UA202013.targetasm.nuclear.fasta.gz')
with open('contig13.fasta','w') as q, open('other-contigs.fasta','w') as r:
    for name,seq in seqs.items():
        (q if name=='Peff-26_013' else r).write('>'+name+'\n'+seq+'\n')
PY
for mapq in 0 20; do
    # bedcov -j excludes deletions/reference skips; the last field is summed depth.
    st bedcov -Q "$mapq" -j regions.bed primary.bam > "region-depth-sums.mapq${mapq}.tsv"
done
"$root/tools/minimap2" -x asm20 -c --eqx --secondary=yes -N 100 -t 16 \
    other-contigs.fasta contig13.fasta > contig13-vs-others.paf 2> contig13-vs-others.log
python3 "$root/code/summarize-assembly-alignment.py" \
    --reference other-contigs.fasta --query contig13.fasta --paf contig13-vs-others.paf \
    --repeatmasker "$root/inputs/UA202013.repeatmasker.out" \
    --gff "$root/inputs/UA202013.helixer.gff" --outdir contig13-vs-others
date -u +%FT%TZ > COMPLETE
