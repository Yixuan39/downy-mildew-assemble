#!/bin/bash
#SBATCH --job-name=kat_seqkit
#SBATCH --partition=compute_partners
#SBATCH --qos=p_brc
#SBATCH --array=0-3
#SBATCH --cpus-per-task=32
#SBATCH --mem=100G
#SBATCH --time=08:00:00

set -euo pipefail
PROJECT_DATA="${PROJECT_DATA:-/share/callahanlabbio/$USER/downy}"

FILES=("$PROJECT_DATA"/results/read-filtering-screening/reads/focal/*.fastq.gz "$PROJECT_DATA"/results/read-filtering-screening/reads/UA202013/*.fastq.gz)
FILE="${FILES[$SLURM_ARRAY_TASK_ID]}"
sample="$(basename "$FILE" .fastq.gz)"

OUT="$PROJECT_DATA/results/read-filtering-screening/coverage-gc"
mkdir -p "$OUT"
WORK="$(mktemp -d "$OUT/work.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
READS="$WORK/$sample.fastq"

zcat "$FILE" > "$READS"
seqkit fx2tab -n -g -j "$SLURM_CPUS_PER_TASK" "$READS" > "$OUT/$sample-gc.tsv"
cd "$WORK"
mamba run -n kat kat sect -n -t "$SLURM_CPUS_PER_TASK" -m 21 -H 2000000000 -o "${sample}_sect" "$READS" "$READS"
cp "${sample}_sect-stats.tsv" "$OUT/$sample-sect-stats.tsv"
