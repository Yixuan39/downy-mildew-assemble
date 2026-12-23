#!/bin/bash
#SBATCH --job-name=qc_proteomes
#SBATCH --partition=compute_partners
#SBATCH --qos=p_brc
#SBATCH --cpus-per-task=32
#SBATCH --mem=64G
#SBATCH --time=02:00:00

set -euo pipefail
REPO_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)"
PROJECT_DATA="${PROJECT_DATA:-/share/callahanlabbio/$USER/downy}"
DB_ROOT="${DB_ROOT:-/share/callahanlabbio/$USER/db}"
PROTEOME_DIR="$PROJECT_DATA/results/repeatmask-gene-prediction/focal/helixer"
IMAGES="$PROJECT_DATA/images"
WORK_ROOT="$PROJECT_DATA/qc/proteome_qc_${SLURM_JOB_ID:-local}"
export SINGULARITY_CACHEDIR="$PROJECT_DATA/.singularity_cache" SINGULARITY_TMPDIR="$WORK_ROOT/stmp"
mkdir -p "$WORK_ROOT/proteins" "$SINGULARITY_CACHEDIR" "$SINGULARITY_TMPDIR"
trap 'rm -rf "$WORK_ROOT"' EXIT

for faa in "$PROTEOME_DIR"/*.faa; do
    sample="$(basename "$faa" .faa)"
    ln -sfn "$faa" "$WORK_ROOT/proteins/$sample.faa"
    singularity exec "$IMAGES/quay.io-biocontainers-compleasm-0.2.10--pyhdfd78af_0.img" compleasm protein \
        -p "$faa" -o "$WORK_ROOT/compleasm_$sample" -t "$SLURM_CPUS_PER_TASK" -L "$DB_ROOT/compleasm" -l stramenopiles
done

singularity exec "$IMAGES/quay.io-biocontainers-busco-5.8.2--pyhdfd78af_0.img" busco \
    -i "$WORK_ROOT/proteins" -m proteins -l stramenopiles_odb12 --offline \
    --download_path "$DB_ROOT/busco_downloads" -c "$SLURM_CPUS_PER_TASK" -f --out_path "$WORK_ROOT" -o busco_protein

QC_DIR="$REPO_ROOT/data/qc_final_assemblies"
cp "$WORK_ROOT/busco_protein/batch_summary.txt" "$QC_DIR/busco_proteomes.tsv"
{
    printf "sample\tmetric\tpct\n"
    for summary in "$WORK_ROOT"/compleasm_*/summary.txt; do
        sample="$(basename "$(dirname "$summary")")"
        awk -F'[:,%]' -v s="${sample#compleasm_}" '!/^#/ && NF >= 2 {gsub(/^[[:space:]]+|[[:space:]]+$/, "", $2); print s "\t" $1 "\t" $2}' "$summary"
    done
} > "$QC_DIR/compleasm_proteomes.tsv"
