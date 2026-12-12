#!/usr/bin/env bash
# Compare the targetasm UA202013* nuclear assembly against the published T2T UA202013 reference
# using reference-guided QUAST (-r) and CIGAR-level minimap2 (asm5) reciprocal coverage + RepeatMasker overlap.
# Mirrors summary artifacts into data/ua202013_comparison/.
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd -- "$SCRIPT_DIR/../.." && pwd)"

REF="${1:?Usage: compare-ua202013.sh <UA202013_ref.fasta[.gz]> <UA202013_star.fasta[.gz]> <repeatmasker.out> [helixer.gff] [outdir]}"
QUERY="${2:?Missing query FASTA}"
RM_OUT="${3:?Missing RepeatMasker .out file}"
GFF="${4:-}"
OUTDIR="${5:-${PROJECT_DATA:-$HOME/project_data/downy}/results/assembly-qc/ua202013_comparison}"
THREADS="${SLURM_CPUS_PER_TASK:-16}"
CACHE_DIR="$REPO_ROOT/data/ua202013_comparison"

mkdir -p "$OUTDIR" "$CACHE_DIR"

# 1. Reference-guided QUAST evaluation (genome fraction, duplication ratio, NGA50, misassemblies)
quast --eukaryote --large -t "$THREADS" -r "$REF" -o "$OUTDIR/quast_ref" "$QUERY"

# 2. CIGAR-level paired-base reciprocal coverage and unaligned repeat enrichment (minimap2 asm5)
minimap2 -x asm5 -c --eqx --secondary=yes -N 100 -t "$THREADS" "$REF" "$QUERY" > "$OUTDIR/asm5.paf"

extra_gff=()
[[ -n "$GFF" && -f "$GFF" ]] && extra_gff=(--gff "$GFF")

python3 "$SCRIPT_DIR/summarize-assembly-alignment.py" \
    --reference "$REF" \
    --query "$QUERY" \
    --paf "$OUTDIR/asm5.paf" \
    --identity-mode paired \
    --repeatmasker "$RM_OUT" \
    "${extra_gff[@]}" \
    --outdir "$OUTDIR/asm5.paired"

cp "$OUTDIR/quast_ref/report.tsv" "$CACHE_DIR/quast_ref_report.tsv"
cp "$OUTDIR/asm5.paired/summary.json" "$CACHE_DIR/ua202013_summary.json"
cp "$OUTDIR/asm5.paired/reciprocal_coverage.tsv" "$CACHE_DIR/ua202013_reciprocal_coverage.tsv"
cp "$OUTDIR/asm5.paired/repeat_enrichment.json" "$CACHE_DIR/ua202013_repeat_enrichment.json"
