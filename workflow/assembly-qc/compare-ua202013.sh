#!/usr/bin/env bash
# Compare the targetasm UA202013* nuclear assembly against the published T2T UA202013 reference
# using reference-guided QUAST (-r), SeqKit, and BEDTools overlap against RepeatMasker annotations.
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd -- "$SCRIPT_DIR/../.." && pwd)"

REF="${1:?Usage: compare-ua202013.sh <UA202013_ref.fasta[.gz]> <UA202013_star.fasta[.gz]> <repeatmasker.out> [outdir]}"
QUERY="${2:?Missing query FASTA}"
RM_OUT="${3:?Missing RepeatMasker .out file}"
OUTDIR="${4:-${PROJECT_DATA:-/share/callahanlabbio/$USER/downy}/results/assembly-qc/ua202013_comparison}"
THREADS="${SLURM_CPUS_PER_TASK:-8}"
CACHE_DIR="$REPO_ROOT/data/ua202013_comparison"

mkdir -p "$OUTDIR" "$CACHE_DIR"

# 1. Reference-guided QUAST evaluation (genome fraction, duplication ratio, aligned/unaligned intervals)
quast --eukaryote --large -t "$THREADS" -r "$REF" -o "$OUTDIR/quast_ref" "$QUERY"

UNALIGNED_INFO="$(ls "$OUTDIR"/quast_ref/contigs_reports/contigs_report_*.unaligned.info)"

# 2. Convert QUAST 1-based closed unaligned intervals and RepeatMasker .out to 0-based BED and intersect with BEDTools
awk -F'\t' 'NR > 1 && $5 != "" {
    n = split($5, parts, ",")
    for (i = 1; i <= n; i++) {
        split(parts[i], c, "-")
        print $1 "\t" (c[1] - 1) "\t" c[2]
    }
}' "$UNALIGNED_INFO" | sort -k1,1 -k2,2n | bedtools merge -i - > "$OUTDIR/quast_unaligned.bed"

awk 'NR > 3 && $1 ~ /^[0-9]+$/ {print $5 "\t" ($6 - 1) "\t" $7}' "$RM_OUT" \
    | sort -k1,1 -k2,2n | bedtools merge -i - > "$OUTDIR/query_repeats.bed"

bedtools intersect -a "$OUTDIR/quast_unaligned.bed" -b "$OUTDIR/query_repeats.bed" \
    | sort -k1,1 -k2,2n | bedtools merge -i - > "$OUTDIR/quast_unaligned_repeats.bed"

ref_bp="$(seqkit fx2tab -i -n -l "$REF" | awk '{s += $2} END {print s + 0}')"
query_bp="$(seqkit fx2tab -i -n -l "$QUERY" | awk '{s += $2} END {print s + 0}')"
sum_bed() { awk '{s += ($3 - $2)} END {print s + 0}' "$1"; }

unaligned_bp="$(sum_bed "$OUTDIR/quast_unaligned.bed")"
genome_repeat_bp="$(sum_bed "$OUTDIR/query_repeats.bed")"
unaligned_repeat_bp="$(sum_bed "$OUTDIR/quast_unaligned_repeats.bed")"

{
    printf "metric\tbp\n"
    printf "reference_bp\t%s\n" "$ref_bp"
    printf "query_bp\t%s\n" "$query_bp"
    printf "quast_aligned_query_bp\t%s\n" "$((query_bp - unaligned_bp))"
    printf "quast_unaligned_query_bp\t%s\n" "$unaligned_bp"
    printf "query_repeatmasker_bp\t%s\n" "$genome_repeat_bp"
    printf "quast_unaligned_repeat_bp\t%s\n" "$unaligned_repeat_bp"
} > "$OUTDIR/ua202013_unaligned_repeats.tsv"

cp "$OUTDIR/quast_ref/report.tsv" "$CACHE_DIR/quast_ref_report.tsv"
cp "$OUTDIR/ua202013_unaligned_repeats.tsv" "$CACHE_DIR/ua202013_unaligned_repeats.tsv"
