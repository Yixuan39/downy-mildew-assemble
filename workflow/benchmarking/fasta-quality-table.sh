#!/bin/bash
#SBATCH --job-name=benchmark_qc
#SBATCH --partition=compute_partners
#SBATCH --qos=p_brc
#SBATCH --cpus-per-task=32
#SBATCH --mem=64G
#SBATCH --time=08:00:00

set -euo pipefail
REPO_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)"
PROJECT_DATA="${PROJECT_DATA:-/share/callahanlabbio/$USER/downy}"
DB_ROOT="${DB_ROOT:-/share/callahanlabbio/$USER/db}"
export SINGULARITY_CACHEDIR="$PROJECT_DATA/.singularity_cache" SINGULARITY_TMPDIR="$PROJECT_DATA/.singularity_tmp" NXF_SINGULARITY_CACHEDIR="$PROJECT_DATA/images"

BENCHMARK_ROOT="$PROJECT_DATA/results/benchmarking"
QC_DIR="$REPO_ROOT/data/benchmark_qc"
INPUT_DIR="$QC_DIR/fasta_inputs_all"
rm -rf "$INPUT_DIR"
mkdir -p "$INPUT_DIR" "$SINGULARITY_CACHEDIR" "$SINGULARITY_TMPDIR"

for f in "$BENCHMARK_ROOT"/{MSU1,OR502AA,SC1982,UA202013}/*/*.fasta.gz; do
    [[ -L "$f" ]] && continue
    rel="${f#"$BENCHMARK_ROOT"/}"
    ln -sfn "$f" "$INPUT_DIR/${rel//\//_}"
done

awk -F'\t' -v OFS='\t' 'BEGIN {print "isolate", "method_id", "seconds"}
    $1 == "Total" {n = split(FILENAME, p, "/"); print p[n - 2], p[n - 1], $2}' \
    "$BENCHMARK_ROOT"/{MSU1,OR502AA,SC1982,UA202013}/*/timing.tsv > "$QC_DIR/runtime.tsv"

nextflow run "$PROJECT_DATA/software/targetasm/main.nf" -profile singularity -w "$PROJECT_DATA/qc/bench_work" \
    --fasta "$INPUT_DIR/*.fasta.gz" \
    --output "$QC_DIR/quality_all_benchmarking.tsv" \
    --quality_library "$DB_ROOT/compleasm" \
    --quality_lineage stramenopiles \
    --qc_tool compleasm
