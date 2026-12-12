#!/usr/bin/env python3
"""Summarize reciprocal assembly coverage from PAF+CIGAR; BED is 0-based half-open.

Counts union coverage, not the sum of alignment lengths. Insertions/deletions
are not counted as aligned bases. Unaligned sequence is not assumed novel.
"""
import argparse
import bisect
import collections
import csv
import gzip
import json
from pathlib import Path
import re


def open_text(path):
    return gzip.open(path, "rt") if str(path).endswith(".gz") else open(path)


def fasta(path):
    result = {}
    name, parts = None, []
    with open_text(path) as handle:
        for line in handle:
            if line.startswith(">"):
                if name is not None:
                    if name in result:
                        raise ValueError("Duplicate FASTA ID: " + name)
                    result[name] = "".join(parts).upper()
                name, parts = line[1:].split()[0], []
            else:
                parts.append(line.strip())
    if name is not None:
        if name in result:
            raise ValueError("Duplicate FASTA ID: " + name)
        result[name] = "".join(parts).upper()
    if not result:
        raise ValueError("Empty FASTA: " + str(path))
    return result


def merge(intervals):
    out = []
    for start, end in sorted(intervals):
        if start < 0 or end <= start:
            raise ValueError("Invalid interval")
        if out and start <= out[-1][1]:
            out[-1] = (out[-1][0], max(out[-1][1], end))
        else:
            out.append((start, end))
    return out


def complement(intervals, length):
    out, cursor = [], 0
    for start, end in merge(intervals):
        if end > length:
            raise ValueError("Interval exceeds sequence length")
        if cursor < start:
            out.append((cursor, start))
        cursor = end
    if cursor < length:
        out.append((cursor, length))
    return out


def intersection_bp(start, end, intervals):
    starts = [x[0] for x in intervals]
    i = max(0, bisect.bisect_right(starts, start) - 1)
    total = 0
    while i < len(intervals) and intervals[i][0] < end:
        a, b = intervals[i]
        total += max(0, min(end, b) - max(start, a))
        i += 1
    return total


def cigar_blocks(fields):
    """Return only columns consuming both sequences, respecting query strand."""
    tags = {x.split(":", 2)[0]: x.split(":", 2)[2] for x in fields[12:]}
    cigar = tags.get("cg")
    if not cigar:
        raise ValueError("PAF cg tag required; use minimap2 -c")
    operations = re.findall(r"(\d+)([MIDNSHP=X])", cigar)
    if "".join(n + op for n, op in operations) != cigar:
        raise ValueError("Unrecognized CIGAR: " + cigar)
    forward = fields[4] == "+"
    q = int(fields[2]) if forward else int(fields[3])
    t = int(fields[7])
    qb, tb = [], []
    for n, op in operations:
        n = int(n)
        if op in "M=X":
            qb.append((q, q + n) if forward else (q - n, q))
            tb.append((t, t + n))
        if op in "MI=X":
            q += n if forward else -n
        if op in "MDN=X":
            t += n
    if q != int(fields[3] if forward else fields[2]) or t != int(fields[8]):
        raise ValueError("CIGAR and PAF spans disagree")
    return qb, tb


def load_paf(path, query, reference, identity_mode="paired"):
    records = []
    with open_text(path) as handle:
        for line in handle:
            f = line.rstrip().split("\t")
            if len(f) < 12:
                raise ValueError("Malformed PAF")
            if len(query[f[0]]) != int(f[1]) or len(reference[f[5]]) != int(f[6]):
                raise ValueError("PAF/FASTA length mismatch")
            qb, tb = cigar_blocks(f)
            paired_bases = sum(b - a for a, b in qb)
            matches = int(f[9])
            if not 0 < paired_bases <= int(f[10]) or not 0 <= matches <= paired_bases:
                raise ValueError("PAF matches/CIGAR/block length disagree")
            block_identity = matches / int(f[10])
            paired_identity = matches / paired_bases
            tags = {x.split(":", 2)[0]: x.split(":", 2)[2] for x in f[12:]}
            records.append(
                dict(
                    query=f[0],
                    reference=f[5],
                    qb=qb,
                    tb=tb,
                    identity=paired_identity if identity_mode == "paired" else block_identity,
                    paired_identity=paired_identity,
                    block_identity=block_identity,
                    length=int(f[10]),
                    mapq=int(f[11]),
                    primary=tags.get("tp") == "P",
                )
            )
    return records


def coverage(records, identity, min_length, primary_only=False):
    query, reference = collections.defaultdict(list), collections.defaultdict(list)
    for r in records:
        if r["identity"] < identity or r["length"] < min_length or (primary_only and not r["primary"]):
            continue
        query[r["query"]].extend(r["qb"])
        reference[r["reference"]].extend(r["tb"])
    return (
        {k: merge(v) for k, v in query.items()},
        {k: merge(v) for k, v in reference.items()},
    )


def repeats(path):
    regions = collections.defaultdict(list)
    classes = collections.defaultdict(lambda: collections.defaultdict(list))
    if path:
        with open_text(path) as handle:
            for line in handle:
                f = line.split()
                if len(f) >= 14 and f[0].isdigit():
                    start, end = int(f[5]) - 1, int(f[6])
                    regions[f[4]].append((start, end))
                    classes[f[4]][f[10]].append((start, end))
    return (
        {k: merge(v) for k, v in regions.items()},
        {k: {c: merge(v) for c, v in cs.items()} for k, cs in classes.items()},
    )


def genes(path):
    out = collections.defaultdict(list)
    if path:
        with open_text(path) as handle:
            for line in handle:
                if line.startswith("#"):
                    continue
                f = line.rstrip().split("\t")
                if len(f) == 9 and f[2] == "gene":
                    out[f[0]].append((int(f[3]) - 1, int(f[4])))
    return out


def write_tsv(path, rows, fields):
    with open(path, "w", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=fields, delimiter="\t")
        writer.writeheader()
        writer.writerows(rows)


def run(args):
    out = Path(args.outdir)
    out.mkdir(parents=True, exist_ok=True)
    query, reference = fasta(args.query), fasta(args.reference)
    records = load_paf(args.paf, query, reference, args.identity_mode)
    qtotal, rtotal = sum(map(len, query.values())), sum(map(len, reference.values()))
    summaries = []
    for identity in (0.95, 0.99):
        for length in (1000, 10000):
            for primary in (False, True):
                qcov, rcov = coverage(records, identity, length, primary)
                qb = sum(b - a for iv in qcov.values() for a, b in iv)
                rb = sum(b - a for iv in rcov.values() for a, b in iv)
                summaries.append(
                    dict(
                        identity_mode=args.identity_mode,
                        identity_min=identity,
                        alignment_length_min=length,
                        primary_only=primary,
                        reference_bp=rtotal,
                        query_bp=qtotal,
                        reference_aligned_bp=rb,
                        query_aligned_bp=qb,
                        reference_recovered_pct=100 * rb / rtotal,
                        query_explained_pct=100 * qb / qtotal,
                        query_unaligned_bp=qtotal - qb,
                        reference_unaligned_bp=rtotal - rb,
                    )
                )
    write_tsv(out / "reciprocal_coverage.tsv", summaries, list(summaries[0]))
    qcov, rcov = coverage(records, args.identity, args.min_length)
    repeat_regions, repeat_classes = repeats(args.repeatmasker)
    gene_regions = genes(args.gff)
    rows, per_contig, class_totals = [], [], collections.Counter()
    with open(out / "query_unaligned.bed", "w") as qb_fh, open(out / "reference_unaligned.bed", "w") as rb_fh:
        for name, seq in reference.items():
            for start, end in complement(rcov.get(name, []), len(seq)):
                rb_fh.write(f"{name}\t{start}\t{end}\n")
        for name, seq in query.items():
            gaps = complement(qcov.get(name, []), len(seq))
            unaligned = repeat_bp = n_bp = 0
            for start, end in gaps:
                qb_fh.write(f"{name}\t{start}\t{end}\n")
                n = seq[start:end].count("N")
                rep = intersection_bp(start, end, repeat_regions.get(name, []))
                unaligned += end - start
                repeat_bp += rep
                n_bp += n
                for cls, iv in repeat_classes.get(name, {}).items():
                    class_totals[cls] += intersection_bp(start, end, iv)
                if end - start >= args.min_region:
                    g = sum(a < end and b > start for a, b in gene_regions.get(name, []))
                    rows.append(
                        dict(
                            contig=name,
                            start0=start,
                            end0=end,
                            length_bp=end - start,
                            repeat_overlap_bp=rep,
                            repeat_overlap_pct=100 * rep / (end - start),
                            overlapping_predicted_genes=g,
                            n_bp=n,
                            gc_pct=100
                            * (seq[start:end].count("G") + seq[start:end].count("C"))
                            / max(1, end - start - n),
                            location="whole_contig"
                            if start == 0 and end == len(seq)
                            else "terminal"
                            if start == 0 or end == len(seq)
                            else "internal",
                        )
                    )
            per_contig.append(
                dict(
                    contig=name,
                    length_bp=len(seq),
                    aligned_bp=len(seq) - unaligned,
                    unaligned_bp=unaligned,
                    unaligned_repeat_bp=repeat_bp,
                    unaligned_n_bp=n_bp,
                    predicted_genes=len(gene_regions.get(name, [])),
                )
            )
    region_fields = [
        "contig",
        "start0",
        "end0",
        "length_bp",
        "repeat_overlap_bp",
        "repeat_overlap_pct",
        "overlapping_predicted_genes",
        "n_bp",
        "gc_pct",
        "location",
    ]
    write_tsv(out / "query_unaligned_regions.tsv", sorted(rows, key=lambda r: -r["length_bp"]), region_fields)
    write_tsv(out / "query_contig_summary.tsv", sorted(per_contig, key=lambda r: -r["unaligned_bp"]), list(per_contig[0]))
    write_tsv(
        out / "unaligned_repeat_classes.tsv",
        [{"repeat_class": c, "overlap_bp": n} for c, n in class_totals.most_common()],
        ["repeat_class", "overlap_bp"],
    )
    selected = next(
        r
        for r in summaries
        if r["identity_min"] == args.identity
        and r["alignment_length_min"] == args.min_length
        and not r["primary_only"]
    )
    unaligned_repeat_bp = sum(r["unaligned_repeat_bp"] for r in per_contig)
    summary = dict(
        selected,
        query_contigs=len(query),
        reference_contigs=len(reference),
        query_length_minus_reference_bp=qtotal - rtotal,
        unaligned_repeat_bp=unaligned_repeat_bp,
        unaligned_n_bp=sum(r["unaligned_n_bp"] for r in per_contig),
        alignment_records=len(records),
        identity_definition="matches / CIGAR M=X columns"
        if args.identity_mode == "paired"
        else "PAF matches / block length including gaps",
        caveat="Unaligned does not establish novelty or contamination; net length difference is not the unaligned amount. Repeat-class overlaps can overlap each other.",
    )
    (out / "summary.json").write_text(json.dumps(summary, indent=2) + "\n")
    if args.repeatmasker:
        genome_repeat_bp = sum(b - a for iv in repeat_regions.values() for a, b in iv)
        aligned_repeat_bp = genome_repeat_bp - unaligned_repeat_bp
        enrichment = dict(
            genome_repeat_bp=genome_repeat_bp,
            genome_repeat_pct=100 * genome_repeat_bp / qtotal,
            unaligned_repeat_pct=100 * unaligned_repeat_bp / max(1, selected["query_unaligned_bp"]),
            aligned_repeat_pct=100 * aligned_repeat_bp / max(1, selected["query_aligned_bp"]),
        )
        (out / "repeat_enrichment.json").write_text(json.dumps(enrichment, indent=2) + "\n")
    print(json.dumps(summary, indent=2))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ["query", "reference", "paf", "outdir"]:
        parser.add_argument("--" + name, required=True)
    parser.add_argument("--repeatmasker")
    parser.add_argument("--gff")
    parser.add_argument(
        "--identity-mode",
        choices=["paired", "block"],
        default="paired",
        help="Filter by paired-column identity (default) or gap-inclusive PAF block identity",
    )
    parser.add_argument("--identity", type=float, default=0.95, choices=[0.95, 0.99])
    parser.add_argument("--min-length", type=int, default=1000, choices=[1000, 10000])
    parser.add_argument("--min-region", type=int, default=1000)
    run(parser.parse_args())
