#!/bin/bash
#SBATCH --job-name=hard_mask
#SBATCH --partition=compute_partners
#SBATCH --qos=p_brc
#SBATCH --array=0-14
#SBATCH --cpus-per-task=32
#SBATCH --mem=128G
#SBATCH --time=2-00:00:00

set -euo pipefail
PROJECT_DATA="${PROJECT_DATA:-/share/callahanlabbio/$USER/downy}"
RM_SEED="${RM_SEED:-12345}"

FILES=("$PROJECT_DATA"/results/assembly-qc/nuclear/*.fasta.gz "$PROJECT_DATA"/inputs/reference-genomes/*.fna.gz)
FILE="${FILES[$SLURM_ARRAY_TASK_ID]}"

if [[ "$FILE" == *.fasta.gz ]]; then
    GROUP=focal; EXT=fasta
else
    GROUP=references; EXT=fna
fi
BASENAME="$(basename "$FILE" ".$EXT.gz")"
RESULT_DIR="$PROJECT_DATA/results/repeatmask-gene-prediction/$GROUP/hardmasked"
TMP_DIR="$RESULT_DIR/${BASENAME}_tmp"
MASK_DIR="$RESULT_DIR/${BASENAME}_masked"
mkdir -p "$TMP_DIR" "$MASK_DIR"
trap 'rm -rf "$TMP_DIR"' EXIT

cd "$TMP_DIR"
gzip -dc "$FILE" > "$TMP_DIR/${BASENAME}.${EXT}"
BuildDatabase -name "$TMP_DIR/db" "$TMP_DIR/${BASENAME}.${EXT}"
RepeatModeler -threads "$SLURM_CPUS_PER_TASK" -srand "$RM_SEED" -database "$TMP_DIR/db" > "$TMP_DIR/${BASENAME}.out"
RepeatMasker -engine ncbi -parallel "$((SLURM_CPUS_PER_TASK / 4))" -gff -lib "$TMP_DIR/db-families.fa" -dir "$MASK_DIR" "$TMP_DIR/${BASENAME}.${EXT}"
gzip -c "$MASK_DIR/${BASENAME}.${EXT}.masked" > "$RESULT_DIR/${BASENAME}.${EXT}.gz"
