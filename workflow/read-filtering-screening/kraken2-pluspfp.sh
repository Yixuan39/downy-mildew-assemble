#!/bin/bash
#SBATCH --job-name=kraken2
#SBATCH --partition=compute_partners
#SBATCH --qos=p_brc
#SBATCH --array=0-3
#SBATCH --cpus-per-task=24
#SBATCH --mem=220G
#SBATCH --time=08:00:00

set -euo pipefail
PROJECT_DATA="${PROJECT_DATA:-/share/callahanlabbio/$USER/downy}"
DB_ROOT="${DB_ROOT:-/share/callahanlabbio/$USER/db}"

FILES=("$PROJECT_DATA"/results/read-filtering-screening/reads/focal/*.fastq.gz "$PROJECT_DATA"/results/read-filtering-screening/reads/UA202013/*.fastq.gz)
FILE="${FILES[$SLURM_ARRAY_TASK_ID]}"
sample="$(basename "$FILE" .fastq.gz)"
RESULT_DIR="$PROJECT_DATA/results/read-filtering-screening/taxonomy"
mkdir -p "$RESULT_DIR"
kraken2 --db "$DB_ROOT/kraken2/PlusPFP" \
    --threads "$SLURM_CPUS_PER_TASK" --confidence 0 \
    --report "$RESULT_DIR/$sample.kreport" \
    --output "$RESULT_DIR/$sample.kraken" "$FILE"
