#!/usr/bin/env python3
"""Refresh paired-column region depths and count reads spanning insertion junctions."""
import argparse
import csv
import json
from pathlib import Path
import re
import subprocess


def main(root):
    root = Path(root)
    out = root / 'results/ua202013-comparison/read-support'
    bam = out / 'primary.bam'
    tool = ['apptainer', 'exec', '--bind', f'{root}:{root}', str(root/'tools/samtools-1.23.1.img'), 'samtools']
    with open(root/'results/ua202013-comparison/asm5.paired/query_unaligned_regions.tsv') as f, open(out/'regions.paired.bed','w') as handle:
        for row in csv.DictReader(f,delimiter='\t'):
            handle.write('\t'.join(row[k] for k in ('contig','start0','end0'))+'\n')
    with open(root/'results/ua202013-comparison/characterization/large-indels.tsv') as f:
        candidates=[r for r in csv.DictReader(f,delimiter='\t') if r['query']=='Peff-26_013' and r['operation']=='I']
    insertion=max(candidates,key=lambda r:int(r['length_bp']))
    name=insertion['query'];start=int(insertion['query_start0']);end=int(insertion['query_end0'])
    with open(out/'contig13-insertion.bed','w') as handle:
        handle.write(f'{name}\t{start}\t{end}\n')
    for mapq in (0,20):
        for bed,stem in [('regions.paired.bed','region-depth-sums.paired'),('contig13-insertion.bed','insertion-depth-sums')]:
            with open(out/f'{stem}.mapq{mapq}.tsv','w') as handle:
                subprocess.run(tool+['bedcov','-Q',str(mapq),'-j',str(out/bed),str(bam)],stdout=handle,check=True)
    results=[]
    for label,position in [('left',start),('right',end)]:
        window=f'{name}:{position-1000+1}-{position+1000}'
        sam=subprocess.run(tool+['view',str(bam),window],capture_output=True,text=True,check=True).stdout
        for mapq in (0,20):
            reads={};strands={}
            for line in sam.splitlines():
                f=line.split('\t')
                if int(f[4])<mapq or int(f[1]) & 0x904:continue
                pos=int(f[3])-1;left=right=0
                for n,op in re.findall(r'(\d+)([MIDNSHP=X])',f[5]):
                    n=int(n)
                    if op in 'M=X':
                        left += max(0,min(pos+n,position)-max(pos,position-1000))
                        right += max(0,min(pos+n,position+1000)-max(pos,position))
                    if op in 'MDN=X':pos+=n
                if left>=900 and right>=900:
                    reads[f[0]]=True;strands[f[0]]=bool(int(f[1]) & 16)
            results.append(dict(junction=label,contig=name,position0=position,mapq_min=mapq,
                                supporting_reads=len(reads),forward_reads=sum(not s for s in strands.values()),
                                reverse_reads=sum(strands.values())))
    with open(out/'contig13-junction-support.tsv','w') as handle:
        writer=csv.DictWriter(handle,fieldnames=list(results[0]),delimiter='\t');writer.writeheader();writer.writerows(results)
    (out/'insertion-support-method.json').write_text(json.dumps(dict(insertion=insertion,
        flank_window_bp=1000,min_paired_bases_per_flank=900,
        filters='primary records; MAPQ 0 or 20; no base-quality threshold',
        caveat='Local read support does not by itself validate the full insertion or establish biological novelty.'),indent=2)+'\n')
    # Retain the original analysis and add the corrected identity definition explicitly.
    subprocess.run(['python3',str(root/'code/summarize-assembly-alignment.paired.py'),
        '--reference',str(out/'other-contigs.fasta'),'--query',str(out/'contig13.fasta'),
        '--paf',str(out/'contig13-vs-others.paf'),'--identity-mode','paired',
        '--repeatmasker',str(root/'inputs/UA202013.repeatmasker.out'),
        '--gff',str(root/'inputs/UA202013.helixer.gff'),
        '--outdir',str(out/'contig13-vs-others.paired')],check=True)
    (out/'INSERTION_SUPPORT_COMPLETE').write_text('complete\n')


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__);parser.add_argument('root')
    main(parser.parse_args().root)
