#!/usr/bin/env python3
"""Compare local inserted/empty allele junctions; counts are not formal genotypes."""
import argparse
import csv
import importlib.util
import json
from pathlib import Path
import re
import subprocess


def flank_support(sam, name, junction, mapq):
    reads = {}
    for line in sam.splitlines():
        if line.startswith('@'):
            continue
        f = line.split('\t')
        if f[2] != name or int(f[4]) < mapq or int(f[1]) & 0x904:
            continue
        operations = [(int(n),op) for n,op in re.findall(r'(\d+)([MIDNSHP=X])',f[5])]
        paired = sum(n for n,op in operations if op in 'M=X')
        nm = next(int(tag[5:]) for tag in f[11:] if tag.startswith('NM:i:'))
        gap = sum(n for n,op in operations if op in 'ID')
        if not paired or 1-max(0,nm-gap)/paired < .99:
            continue
        pos = int(f[3])-1;left=right=0
        for n,op in operations:
            if op in 'M=X':
                left += max(0,min(pos+n,junction)-max(pos,junction-1000))
                right += max(0,min(pos+n,junction+1000)-max(pos,junction))
            if op in 'MDN=X':pos += n
        if left>=900 and right>=900:
            reads[f[0]] = bool(int(f[1]) & 16)
    return reads


def main(root):
    root=Path(root);out=root/'results/ua202013-comparison/local-alleles';out.mkdir(parents=True,exist_ok=True)
    spec=importlib.util.spec_from_file_location('common',root/'code/summarize-assembly-alignment.paired.py')
    m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
    seq=m.fasta(root/'inputs/UA202013.targetasm.nuclear.fasta.gz')['Peff-26_013']
    start,end,flank=802473,919709,2000
    alleles=out/'alleles.fasta'
    alleles.write_text('>inserted\n'+seq[start-flank:end+flank]+'\n>empty\n'+seq[start-flank:start]+seq[end:end+flank]+'\n')
    st=['apptainer','exec','--bind',f'{root}:{root}',str(root/'tools/samtools-1.23.1.img'),'samtools']
    subset=out/'locus.bam'
    subprocess.run(st+['view','-b','-o',str(subset),str(root/'results/ua202013-comparison/read-support/primary.bam'),f'Peff-26_013:{start-flank+1}-{end+flank}'],check=True)
    with open(out/'locus.fastq','w') as f:
        subprocess.run(st+['fastq','-n',str(subset)],stdout=f,check=True)
    with open(out/'alleles.sam','w') as sam,open(out/'mapping.log','w') as log:
        subprocess.run([str(root/'tools/minimap2'),'-ax','map-hifi','--secondary=yes','-N','20','-t','1',str(alleles),str(out/'locus.fastq')],stdout=sam,stderr=log,check=True)
    sam=(out/'alleles.sam').read_text();rows=[]
    for name,label,junction in [('inserted','inserted_left',flank),('inserted','inserted_right',flank+end-start),('empty','empty_junction',flank)]:
        for mapq in (0,20):
            support=flank_support(sam,name,junction,mapq)
            rows.append(dict(allele=name,junction=label,position0=junction,mapq_min=mapq,
                             supporting_reads=len(support),forward_reads=sum(not strand for strand in support.values()),
                             reverse_reads=sum(support.values())))
            (out/f'{label}.mapq{mapq}.readids.txt').write_text(''.join(name+'\n' for name in sorted(support)))
    m.write_tsv(out/'junction-support.tsv',rows,list(rows[0]))
    (out/'method.json').write_text(json.dumps(dict(query='Peff-26_013',insertion_start0=start,insertion_end0=end,
        flank_bp=flank,junction_window_bp=1000,min_paired_bp_each_side=900,min_paired_identity=.99,
        caveat='Locus reads were selected from the original primary BAM; alternative alignments outside this locus are not modeled. Junction counts are descriptive and do not establish diploid genotype or allele frequency.'),indent=2)+'\n')
    (out/'COMPLETE').write_text('complete\n')


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__);parser.add_argument('root');main(parser.parse_args().root)
