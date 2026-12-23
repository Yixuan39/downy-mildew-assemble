#!/bin/bash
#SBATCH --job-name=diamond_blastp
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
RESULT_DIR="$PROJECT_DATA/results/functional-annotation/blastp"
mkdir -p "$RESULT_DIR"
BASENAME="$(basename "$FILE" .faa)"

mamba run -n diamond diamond blastp \
    --threads "${SLURM_CPUS_PER_TASK:-24}" \
    --evalue 1e-3 \
    --max-target-seqs 1 \
    --db "$DB_ROOT/diamond/nr.dmnd" \
    --sensitive \
    --index-chunks 1 \
    --query "$FILE" \
    --header simple \
    --out "$RESULT_DIR/$BASENAME.tsv" \
    --outfmt 6 qseqid sseqid pident length qlen slen evalue qstart qend sstart send staxids sphylums sgenus sspecies
