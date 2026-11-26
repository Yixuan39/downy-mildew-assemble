#!/usr/bin/env python3
"""Characterize conditional unaligned regions; do not infer sequence novelty."""
import argparse
import collections
import csv
import importlib.util
import json
from pathlib import Path
import re
import statistics


def main(root):
    root = Path(root)
    # This filename is versioned on the review run; ordinary runs use the source name.
    helper = root / 'code/summarize-assembly-alignment.paired.py'
    if not helper.exists():
        helper = root / 'code/summarize-assembly-alignment.py'
    spec = importlib.util.spec_from_file_location('common', helper)
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    out = root / 'results/ua202013-comparison/characterization'
    out.mkdir(parents=True, exist_ok=True)
    query = m.fasta(root / 'inputs/UA202013.targetasm.nuclear.fasta.gz')
    reference = m.fasta(root / 'inputs/UA202013.reference.fasta.gz')
    repeats, classes = m.repeats(root / 'inputs/UA202013.repeatmasker.out')
    genes = m.genes(root / 'inputs/UA202013.helixer.gff')
    summary = json.loads((root / 'results/ua202013-comparison/asm5.paired/summary.json').read_text())
    repeat_total = sum(b-a for name in query for a,b in repeats.get(name, []))
    total = sum(map(len, query.values()))
    u, r = summary['query_unaligned_bp'], summary['unaligned_repeat_bp']
    enrichment = dict(genome_repeat_bp=repeat_total, genome_repeat_pct=100*repeat_total/total,
                      unaligned_repeat_pct=100*r/u, aligned_repeat_pct=100*(repeat_total-r)/(total-u))
    (out / 'repeat-enrichment.json').write_text(json.dumps(enrichment, indent=2)+'\n')

    hits = collections.defaultdict(list)
    with open(root / 'inputs/UA202013.diamond.tsv') as handle:
        for row in csv.DictReader(handle, delimiter='\t'):
            # Query-coordinate coverage avoids counting alignment gaps as query bases.
            cov = (abs(int(row['qend'])-int(row['qstart']))+1)/int(row['qlen'])
            if float(row['evalue']) <= 1e-10 and cov >= .5:
                hits[row['qseqid'].rsplit('_', 1)[0]].append(row)
    rows = []
    for name in query:
        selected = hits[name]
        species = collections.Counter(x['sspecies'] for x in selected)
        rows.append(dict(contig=name, predicted_genes=len(genes.get(name, [])),
                         qualifying_protein_hits=len(selected),
                         exclusively_oomycota_hits=sum(x['sphylums']=='Oomycota' for x in selected),
                         median_protein_identity=statistics.median(float(x['pident']) for x in selected) if selected else '',
                         top_species='; '.join(f'{sp} ({n})' for sp,n in species.most_common(3))))
    m.write_tsv(out / 'contig-protein-homology.tsv', rows, list(rows[0]))

    records = m.load_paf(root / 'results/ua202013-comparison/asm5.paf', query, reference, 'paired')
    selected = [r for r in records if r['identity'] >= .95 and r['length'] >= 1000 and r['primary']]
    events = {name: collections.Counter({0:0, len(seq):0}) for name,seq in reference.items()}
    for record in selected:
        for start,end in record['tb']:
            events[record['reference']][start] += 1
            events[record['reference']][end] -= 1
    multiplicity = []
    with open(out / 'reference-multiple-primary-coverage.bed', 'w') as handle:
        for name,positions in events.items():
            counts = collections.Counter();depth=0;last=0
            for position,change in sorted(positions.items()):
                counts[depth] += position-last
                if depth>=2 and position>last:
                    handle.write(f'{name}\t{last}\t{position}\t{depth}\n')
                last=position;depth+=change
            if depth!=0:raise ValueError('Coverage sweep not balanced')
            multiplicity.append(dict(reference=name,length_bp=len(reference[name]),
                                     uncovered_bp=counts[0],covered_once_bp=counts[1],
                                     covered_twice_bp=counts[2],covered_three_or_more_bp=sum(n for d,n in counts.items() if d>=3),
                                     summed_paired_alignment_bp=sum(d*n for d,n in counts.items())))
    m.write_tsv(out / 'reference-primary-alignment-multiplicity.tsv', multiplicity, list(multiplicity[0]))

    indels=[]
    with open(root / 'results/ua202013-comparison/asm5.paf') as handle:
        for line in handle:
            f=line.rstrip().split('\t');tags={x.split(':',2)[0]:x.split(':',2)[2] for x in f[12:]}
            ops=[(int(n),op) for n,op in re.findall(r'(\d+)([MIDNSHP=X])',tags['cg'])]
            paired=sum(n for n,op in ops if op in 'M=X')
            if tags.get('tp')!='P' or int(f[10])<1000 or int(f[9])/paired < .95:continue
            forward=f[4]=='+';q=int(f[2]) if forward else int(f[3]);t=int(f[7])
            for n,op in ops:
                if op in 'ID' and n>=10000:
                    qs,qe=(q,q+n) if forward else (q-n,q)
                    if op=='D':qs=qe=q
                    indels.append(dict(query=f[0],query_start0=qs,query_end0=qe,
                                       reference=f[5],reference_start0=t,reference_end0=t+n if op=='D' else t,
                                       operation=op,length_bp=n,block_identity_pct=100*int(f[9])/int(f[10]),
                                       paired_identity_pct=100*int(f[9])/paired,
                                       query_repeat_overlap_bp=m.intersection_bp(qs,qe,repeats.get(f[0],[])) if op=='I' else '',
                                       query_overlapping_predicted_genes=sum(a<qe and b>qs for a,b in genes.get(f[0],[])) if op=='I' else ''))
                if op in 'MI=X':q+=n if forward else -n
                if op in 'MDN=X':t+=n
    if indels:m.write_tsv(out / 'large-indels.tsv', sorted(indels,key=lambda r:-r['length_bp']), list(indels[0]))
    print(json.dumps(enrichment,indent=2))


if __name__ == '__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('root')
    main(parser.parse_args().root)
