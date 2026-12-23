#!/bin/bash
#SBATCH --job-name=eggnog
#SBATCH --partition=compute_partners
#SBATCH --qos=p_brc
#SBATCH --array=0-3
#SBATCH --cpus-per-task=24
#SBATCH --mem=64G
#SBATCH --time=1-00:00:00

set -euo pipefail
PROJECT_DATA="${PROJECT_DATA:-/share/callahanlabbio/$USER/downy}"
DB_ROOT="${DB_ROOT:-/share/callahanlabbio/$USER/db}"

FILES=("$PROJECT_DATA"/results/repeatmask-gene-prediction/focal/helixer/*.faa)
FILE="${FILES[$SLURM_ARRAY_TASK_ID]}"
BASENAME="$(basename "$FILE" .faa)"
RESULT_DIR="$PROJECT_DATA/results/functional-annotation/eggnog-mapper"
ANNOTATION_TMP="$RESULT_DIR/${BASENAME}_tmp"
mkdir -p "$RESULT_DIR/$BASENAME" "$ANNOTATION_TMP"
trap 'rm -rf "$ANNOTATION_TMP"' EXIT

mamba run -n eggnog-mapper emapper.py \
    -i "$FILE" \
    --itype proteins \
    -m diamond \
    --cpu "${SLURM_CPUS_PER_TASK:-24}" \
    --data_dir "$DB_ROOT/eggnog" \
    --output "$BASENAME" \
    --output_dir "$RESULT_DIR/$BASENAME" \
    --temp_dir "$ANNOTATION_TMP" \
    --override \
    --sensmode sensitive \
    --tax_scope eukaryota \
    --go_evidence non-electronic
