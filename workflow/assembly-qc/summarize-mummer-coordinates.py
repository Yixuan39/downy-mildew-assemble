#!/usr/bin/env python3
"""Union MUMmer show-coords -THrcl spans; spans include internal alignment gaps."""
import argparse
import csv
import importlib.util
from pathlib import Path

spec = importlib.util.spec_from_file_location('paf_summary', Path(__file__).with_name('summarize-assembly-alignment.py'))
common = importlib.util.module_from_spec(spec)
spec.loader.exec_module(common)


def main(args):
    root = Path(args.directory)
    query, reference = common.fasta(args.query), common.fasta(args.reference)
    qtotal, rtotal = sum(map(len, query.values())), sum(map(len, reference.values()))
    rows = []
    for path in sorted(root.glob('id*-len*-*.coords.tsv')):
        qintervals, rintervals = {}, {}
        records = 0
        for line in path.read_text().splitlines():
            f = line.split('\t')
            if len(f) != 13:
                raise ValueError('Expected show-coords -THrcl with 13 fields')
            rname, qname = f[11:13]
            if len(reference[rname]) != int(f[7]) or len(query[qname]) != int(f[8]):
                raise ValueError('FASTA/coordinate length mismatch')
            for iv, name, a, b, seq in [(rintervals, rname, int(f[0]), int(f[1]), reference),
                                        (qintervals, qname, int(f[2]), int(f[3]), query)]:
                start, end = min(a, b) - 1, max(a, b)
                if not 0 <= start < end <= len(seq[name]):
                    raise ValueError('Invalid MUMmer coordinates')
                iv.setdefault(name, []).append((start, end))
            records += 1
        qcov = {k: common.merge(v) for k, v in qintervals.items()}
        rcov = {k: common.merge(v) for k, v in rintervals.items()}
        qb = sum(b - a for intervals in qcov.values() for a, b in intervals)
        rb = sum(b - a for intervals in rcov.values() for a, b in intervals)
        rows.append(dict(filter=path.name.removesuffix('.coords.tsv'), records=records,
                         reference_bp=rtotal, query_bp=qtotal,
                         reference_aligned_span_bp=rb, query_aligned_span_bp=qb,
                         reference_recovered_pct=100 * rb / rtotal,
                         query_explained_pct=100 * qb / qtotal,
                         query_unaligned_span_bp=qtotal - qb,
                         reference_unaligned_span_bp=rtotal - rb))
        if path.name == 'id95-len1000-all.coords.tsv':
            with open(root / 'query_unaligned.bed', 'w') as handle:
                for name, seq in query.items():
                    for start, end in common.complement(qcov.get(name, []), len(seq)):
                        handle.write(f'{name}\t{start}\t{end}\n')
            contigs = [dict(contig=name, length_bp=len(seq), aligned_span_bp=sum(b-a for a,b in qcov.get(name, [])))
                       for name, seq in query.items()]
            common.write_tsv(root / 'query_contig_summary.tsv', contigs, list(contigs[0]))
    if not rows:
        raise ValueError('No coordinates files found')
    common.write_tsv(root / 'reciprocal_coverage.tsv', rows, list(rows[0]))


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ('directory', 'query', 'reference'):
        parser.add_argument('--' + name, required=True)
    main(parser.parse_args())
