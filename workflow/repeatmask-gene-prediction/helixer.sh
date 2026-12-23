#!/bin/bash
#SBATCH --job-name=helixer
#SBATCH --partition=gpu_partners
#SBATCH --qos=scavenger_gpu
#SBATCH --gres=gpu:1
#SBATCH --array=0-14
#SBATCH --cpus-per-task=16
#SBATCH --mem=64G
#SBATCH --time=08:00:00

set -euo pipefail
PROJECT_DATA="${PROJECT_DATA:-/share/callahanlabbio/$USER/downy}"
SOFTWARE_ROOT="${SOFTWARE_ROOT:-/usr/local/usrapps/callahanlabbio/software}"
HELIXER_SIF="${HELIXER_SIF:-$SOFTWARE_ROOT/helixer-docker_helixer_v0.3.6_cuda_12.2.2-cudnn8.sif}"

FILES=("$PROJECT_DATA"/results/repeatmask-gene-prediction/focal/hardmasked/*.fasta.gz "$PROJECT_DATA"/results/repeatmask-gene-prediction/references/hardmasked/*.fna.gz)
FILE="${FILES[$SLURM_ARRAY_TASK_ID]}"

if [[ "$FILE" == *.fasta.gz ]]; then
    BASENAME="$(basename "$FILE" .fasta.gz)"
    RESULT_DIR="$PROJECT_DATA/results/repeatmask-gene-prediction/focal/helixer"
else
    BASENAME="$(basename "$FILE" .fna.gz)"
    RESULT_DIR="$PROJECT_DATA/results/repeatmask-gene-prediction/references/helixer/$BASENAME"
fi
mkdir -p "$RESULT_DIR"
FASTA_TMP="$(mktemp -d "$RESULT_DIR/helixer.XXXXXX")"
trap 'rm -rf "$FASTA_TMP"' EXIT
gzip -dc "$FILE" > "$FASTA_TMP/input.fasta"

singularity run --nv --bind "$PROJECT_DATA:$PROJECT_DATA" "$HELIXER_SIF" Helixer.py \
    --fasta-path "$FASTA_TMP/input.fasta" --lineage fungi \
    --min-coding-length 150 \
    --gff-output-path "$RESULT_DIR/${BASENAME}.gff"

sed -i 's/ID=_/ID=/g; s/Parent=_/Parent=/g' "$RESULT_DIR/${BASENAME}.gff"
gffread "$RESULT_DIR/${BASENAME}.gff" -g "$FASTA_TMP/input.fasta" -y "$RESULT_DIR/${BASENAME}.faa"
