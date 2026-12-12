#!/usr/bin/env bash
# Export per-contig length, ambiguous-base (N), and GC summaries for partitioned mitochondrial
# candidates and finalized nuclear assemblies using SeqKit (Shen et al., 2024).
# Run: bash workflow/assembly-qc/export-contig-metrics.sh
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd -- "$SCRIPT_DIR/../.." && pwd)"
PROJECT_DATA="${PROJECT_DATA:-$HOME/project_data/downy}"
QC_ROOT="$PROJECT_DATA/results/assembly-qc"
MITO_DIR="$QC_ROOT/mitochondrial"
NUCLEAR_DIR="$QC_ROOT/nuclear"

ASSEMBLIES=(
    Peronospora_effusa_UA202013_star
    Pseudoperonospora_cubensis_MSU1
    Pseudoperonospora_cubensis_SC1982
    Pseudoperonospora_humuli_OR502AA
)

{
    printf "assembly\tcontig\tlength_bp\tn_bp\tgc_pct\n"
    for asm in "${ASSEMBLIES[@]}"; do
        f="$MITO_DIR/${asm}.fasta.gz"
        [[ -s "$f" ]] || { echo "Missing mitochondrial FASTA: $f" >&2; exit 1; }
        seqkit fx2tab -i -n -l -C N -g "$f" | awk -F'\t' -v a="$asm" 'BEGIN{OFS="\t"} {print a, $1, $2, $3, $4}'
    done
} > "$REPO_ROOT/data/mitochondrial_contigs_detail.tsv"

{
    printf "assembly\tcontig\tlength_bp\tgc_pct\n"
    for asm in "${ASSEMBLIES[@]}"; do
        f="$NUCLEAR_DIR/${asm}.fasta.gz"
        [[ -s "$f" ]] || f="$QC_ROOT/nuclear-presplit/${asm}.fasta.gz"
        [[ -s "$f" ]] || { echo "Missing nuclear FASTA: $f" >&2; exit 1; }
        seqkit fx2tab -i -n -l -g "$f" | awk -F'\t' -v a="$asm" 'BEGIN{OFS="\t"} {print a, $1, $2, $3}'
    done
} > "$REPO_ROOT/data/nuclear_contig_lengths.tsv"
