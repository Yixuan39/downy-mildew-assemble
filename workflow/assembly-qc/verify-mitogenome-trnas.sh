#!/usr/bin/env bash
# Summarize mitochondrial genome length and GC content with SeqKit (Shen et al., 2024)
# and predict/verify organellar tRNAs and anticodons across the 14 compared oomycete
# mitochondrial genomes with tRNAscan-SE v2.0 (Chan et al., 2021).
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd -- "$SCRIPT_DIR/../.." && pwd)"
MT_DIR="${1:-$REPO_ROOT/data/mt_linkage}"
SPLIT_DIR="$MT_DIR/split"
THREADS="${SLURM_CPUS_PER_TASK:-4}"

[[ -d "$SPLIT_DIR" ]] || { echo "Run workflow/assembly-qc/mt-linkage-plot.sh first to populate $SPLIT_DIR" >&2; exit 1; }

# 1. Sequence length and GC (%) via SeqKit
{
    printf "record\tlength_bp\tgc_pct\n"
    seqkit fx2tab -i -n -l -g "$SPLIT_DIR"/*.fna
} > "$MT_DIR/mitogenome_seqkit_stats.tsv"

# 2. Organellar tRNA and anticodon prediction via tRNAscan-SE (-O organellar mode)
cat "$SPLIT_DIR"/*.fna > "$MT_DIR/.all_14_mitogenomes.tmp.fna"
trap 'rm -f "$MT_DIR/.all_14_mitogenomes.tmp.fna"' EXIT

rm -f "$MT_DIR/mitogenome_trnascan_se.tsv"
tRNAscan-SE -O -q --thread "$THREADS" -o "$MT_DIR/mitogenome_trnascan_se.tsv" "$MT_DIR/.all_14_mitogenomes.tmp.fna"
