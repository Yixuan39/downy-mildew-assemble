#!/usr/bin/env bash
# Compare the targetasm UA202013* nuclear assembly against the published T2T UA202013 reference
# using standard tools: QUAST (-r), minimap2 (asm5), seqkit, and bedtools.
set -euo pipefail

REF="${1:?Usage: compare-ua202013.sh <UA202013_ref.fasta[.gz]> <UA202013_star.fasta[.gz]> <repeatmasker.out> <outdir>}"
QUERY="${2:?Missing query FASTA}"
RM_OUT="${3:?Missing RepeatMasker .out file}"
OUTDIR="${4:?Missing output directory}"
THREADS="${SLURM_CPUS_PER_TASK:-16}"

mkdir -p "$OUTDIR"

# 1. Reference-guided QUAST evaluation (genome fraction, duplication ratio, NGA50, misassemblies)
quast --eukaryote --large -t "$THREADS" -r "$REF" -o "$OUTDIR/quast_ref" "$QUERY"

# 2. Interval-merged alignment coverage and unaligned repeat overlap (minimap2 asm5 + bedtools)
seqkit fx2tab -i -n -l "$REF"   | awk '{print $1"\t0\t"$2}' | sort -k1,1 -k2,2n > "$OUTDIR/ref_all.bed"
seqkit fx2tab -i -n -l "$QUERY" | awk '{print $1"\t0\t"$2}' | sort -k1,1 -k2,2n > "$OUTDIR/query_all.bed"

minimap2 -cx asm5 -t "$THREADS" "$REF" "$QUERY" > "$OUTDIR/asm5.paf"

# Retain alignments >= 1 kb and >= 95% block identity, then merge overlapping intervals
awk '$11 >= 1000 && ($10 / $11) >= 0.95 {print $6"\t"$8"\t"$9}' "$OUTDIR/asm5.paf" \
    | sort -k1,1 -k2,2n | bedtools merge -i - > "$OUTDIR/ref_aligned.bed"
awk '$11 >= 1000 && ($10 / $11) >= 0.95 {print $1"\t"$3"\t"$4}' "$OUTDIR/asm5.paf" \
    | sort -k1,1 -k2,2n | bedtools merge -i - > "$OUTDIR/query_aligned.bed"

bedtools subtract -a "$OUTDIR/query_all.bed" -b "$OUTDIR/query_aligned.bed" > "$OUTDIR/query_unaligned.bed"

awk 'NR > 3 && $1 ~ /^[0-9]+$/ {print $5"\t"($6 - 1)"\t"$7}' "$RM_OUT" \
    | sort -k1,1 -k2,2n | bedtools merge -i - > "$OUTDIR/query_repeats.bed"

bedtools intersect -a "$OUTDIR/query_unaligned.bed" -b "$OUTDIR/query_repeats.bed" > "$OUTDIR/query_unaligned_repeats.bed"

sum_bed() { awk '{s += ($3 - $2)} END {print s + 0}' "$1"; }
{
    printf "metric\tbp\n"
    printf "ref_total_bp\t%s\n" "$(sum_bed "$OUTDIR/ref_all.bed")"
    printf "ref_aligned_bp\t%s\n" "$(sum_bed "$OUTDIR/ref_aligned.bed")"
    printf "query_total_bp\t%s\n" "$(sum_bed "$OUTDIR/query_all.bed")"
    printf "query_aligned_bp\t%s\n" "$(sum_bed "$OUTDIR/query_aligned.bed")"
    printf "query_unaligned_bp\t%s\n" "$(sum_bed "$OUTDIR/query_unaligned.bed")"
    printf "query_unaligned_repeat_bp\t%s\n" "$(sum_bed "$OUTDIR/query_unaligned_repeats.bed")"
} > "$OUTDIR/bedtools_summary.tsv"
