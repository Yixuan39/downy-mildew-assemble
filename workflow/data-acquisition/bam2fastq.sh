#!/bin/bash
#SBATCH --job-name=bam2fq
#SBATCH --partition=compute_partners
#SBATCH --qos=p_brc
#SBATCH --array=0-2
#SBATCH --cpus-per-task=24
#SBATCH --mem=32G
#SBATCH --time=08:00:00

set -euo pipefail
PROJECT_DATA="${PROJECT_DATA:-/share/callahanlabbio/$USER/downy}"

FILES=("$PROJECT_DATA"/inputs/hifi/focal/bam/*/*.bam)
FILE="${FILES[$SLURM_ARRAY_TASK_ID]}"
OUTPUT_DIR="$PROJECT_DATA/inputs/hifi/focal/fastq"
mkdir -p "$OUTPUT_DIR"
bam2fastq --output "$OUTPUT_DIR/$(basename "$(dirname "$FILE")")" "$FILE"
