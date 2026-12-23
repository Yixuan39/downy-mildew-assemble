#!/bin/bash
#SBATCH --job-name=benchmark_hifiasm
#SBATCH --partition=compute_partners
#SBATCH --qos=p_brc
#SBATCH --constraint=turin&epyc9655
#SBATCH --cpus-per-task=64
#SBATCH --mem=512G
#SBATCH --time=10-00:00:00
#SBATCH --array=0-3

set -euo pipefail
PROJECT_DATA="${PROJECT_DATA:-/share/callahanlabbio/$USER/downy}"
IMAGES="$PROJECT_DATA/images"
READ_DIR="$PROJECT_DATA/results/read-filtering-screening/reads"
export SINGULARITY_BIND="/share/callahanlabbio"

case "$SLURM_ARRAY_TASK_ID" in
    0) SAMPLE=UA202013 READS="$READ_DIR/UA202013/UA202013.fastq.gz" ;;
    1) SAMPLE=MSU1 READS="$READ_DIR/focal/Quesada_SQIIe_MSU1.fastq.gz" ;;
    2) SAMPLE=SC1982 READS="$READ_DIR/focal/Quesada_SQIIe_SC1982.fastq.gz" ;;
    3) SAMPLE=OR502AA READS="$READ_DIR/focal/Quesada_SQIIe_Phumuli.fastq.gz" ;;
esac

OUTDIR="$PROJECT_DATA/results/benchmarking/$SAMPLE/hifiasm"
TIMING="$OUTDIR/timing.tsv"
mkdir -p "$OUTDIR"
printf "step\tseconds\n" > "$TIMING"

run_step() {
    local step="$1" start=$(date +%s); shift
    "$@"
    printf "%s\t%s\n" "$step" "$(( $(date +%s) - start ))" >> "$TIMING"
}

run_step "assembly" \
    singularity exec "$IMAGES/quay.io-biocontainers-hifiasm-0.25.0--h5ca1c30_0.img" \
    hifiasm -t "$SLURM_CPUS_PER_TASK" -l 2 --primary -o "$OUTDIR/$SAMPLE" "$READS"

run_step "gfa_to_fasta" \
    bash -o pipefail -c 'singularity exec "$1" gfatools gfa2fa "$2" | gzip > "$3"' _ \
    "$IMAGES/quay.io-biocontainers-gfatools-0.5.5--h577a1d6_0.img" "$OUTDIR/$SAMPLE.p_ctg.gfa" "$OUTDIR/$SAMPLE.fasta.gz"

awk -F'\t' 'NR > 1 {total += $2} END {print "Total\t" total}' "$TIMING" >> "$TIMING"
