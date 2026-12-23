#!/bin/bash
#SBATCH --job-name=interproscan
#SBATCH --partition=compute_partners
#SBATCH --qos=p_brc
#SBATCH --array=0-3
#SBATCH --cpus-per-task=24
#SBATCH --mem=64G
#SBATCH --time=1-00:00:00

set -euo pipefail
PROJECT_DATA="${PROJECT_DATA:-/share/callahanlabbio/$USER/downy}"
DB_ROOT="${DB_ROOT:-/share/callahanlabbio/$USER/db}"
SOFTWARE_ROOT="${SOFTWARE_ROOT:-/usr/local/usrapps/callahanlabbio/software}"

FILES=("$PROJECT_DATA"/results/repeatmask-gene-prediction/focal/helixer/*.faa)
FILE="${FILES[$SLURM_ARRAY_TASK_ID]}"
BASENAME="$(basename "$FILE" .faa)"
RESULT_DIR="$PROJECT_DATA/results/functional-annotation/interproscan"
ANNOTATION_TMP="$RESULT_DIR/${BASENAME}_tmp"
mkdir -p "$RESULT_DIR/$BASENAME" "$ANNOTATION_TMP"
trap 'rm -rf "$ANNOTATION_TMP"' EXIT

singularity exec \
    --bind "$PROJECT_DATA:$PROJECT_DATA" \
    --bind "$DB_ROOT/interproscan-5.77-108.0/data:/opt/interproscan/data" \
    "$SOFTWARE_ROOT/interproscan_5.77-108.0.sif" \
    /opt/interproscan/interproscan.sh \
    --cpu "${SLURM_CPUS_PER_TASK:-24}" \
    --output-dir "$RESULT_DIR/$BASENAME" \
    --formats TSV,GFF3 \
    --disable-precalc \
    --goterms \
    --iprlookup \
    --pathways \
    --input "$FILE" \
    --tempdir "$ANNOTATION_TMP"
