#!/bin/bash
#SBATCH --job-name=blastn_mito
#SBATCH --partition=compute_partners
#SBATCH --qos=p_brc
#SBATCH --array=0-10
#SBATCH --cpus-per-task=4
#SBATCH --mem=16G
#SBATCH --time=02:00:00

set -euo pipefail
PROJECT_DATA="${PROJECT_DATA:-/share/callahanlabbio/$USER/downy}"

FILES=("$PROJECT_DATA"/inputs/reference-genomes/*.fna.gz)
FILE="${FILES[$SLURM_ARRAY_TASK_ID]}"
RESULT_DIR="$PROJECT_DATA/results/assembly-qc/reference-mito-hits"
mkdir -p "$RESULT_DIR"
BASENAME="$(basename "$FILE" .fna.gz)"
QUERY="$(mktemp "$RESULT_DIR/${BASENAME}.XXXXXX.fna")"
trap 'rm -f "$QUERY"' EXIT
gzip -dc "$FILE" > "$QUERY"

blastn -query "$QUERY" \
    -subject "$PROJECT_DATA/inputs/reference-mitochondria/KT072718.1.fna" \
    -outfmt "6 qseqid sseqid pident length qlen qstart qend slen sstart send evalue" \
    -max_target_seqs 1 \
    -max_hsps 1 \
    -out "$RESULT_DIR/$BASENAME.mito.tsv"
