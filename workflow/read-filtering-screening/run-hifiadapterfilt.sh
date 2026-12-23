#!/bin/bash
#SBATCH --job-name=adapterfilt
#SBATCH --partition=compute_partners
#SBATCH --qos=p_brc
#SBATCH --array=0-3
#SBATCH --cpus-per-task=32
#SBATCH --mem=64G
#SBATCH --time=08:00:00

set -euo pipefail
PROJECT_DATA="${PROJECT_DATA:-/share/callahanlabbio/$USER/downy}"

FILES=("$PROJECT_DATA"/inputs/hifi/focal/fastq/*.fastq.gz "$PROJECT_DATA"/inputs/hifi/UA202013/*.fastq.gz)
FILE="${FILES[$SLURM_ARRAY_TASK_ID]}"
sample="$(basename "$FILE" .fastq.gz)"
if [[ "$FILE" == */UA202013/* ]]; then
    FILTERED="$PROJECT_DATA/results/read-filtering-screening/reads/UA202013"
else
    FILTERED="$PROJECT_DATA/results/read-filtering-screening/reads/focal"
fi
mkdir -p "$FILTERED"
cd "$(dirname "$FILE")"
hifiadapterfilt.sh -p "$sample" -o "$FILTERED" -t "$SLURM_CPUS_PER_TASK"
mv "$FILTERED/$sample.filt.fastq.gz" "$FILTERED/$sample.fastq.gz"
