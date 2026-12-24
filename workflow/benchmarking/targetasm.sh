#!/bin/bash
#SBATCH --job-name=benchmark_targetasm
#SBATCH --partition=compute_partners
#SBATCH --qos=p_brc
#SBATCH --constraint=turin&epyc9655
#SBATCH --cpus-per-task=64
#SBATCH --mem=512G
#SBATCH --tmp=500G
#SBATCH --time=24:00:00
#SBATCH --array=0-6

set -euo pipefail
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DATA="${PROJECT_DATA:-/share/callahanlabbio/$USER/downy}"
DB_ROOT="${DB_ROOT:-/share/callahanlabbio/$USER/db}"
LOCAL_DB="/scratch/${USER}_fcsgx_db"
export SINGULARITY_CACHEDIR="$PROJECT_DATA/.singularity_cache" SINGULARITY_TMPDIR="/scratch/${USER}_${SLURM_JOB_ID}_${SLURM_ARRAY_TASK_ID}_stmp" NXF_SINGULARITY_CACHEDIR="$PROJECT_DATA/images" SINGULARITY_BIND="/share/callahanlabbio,$LOCAL_DB"
READ_DIR="$PROJECT_DATA/results/read-filtering-screening/reads"

case "$SLURM_ARRAY_TASK_ID" in
    0) SAMPLE=UA202013 METHOD=targetasm_no_downsample READS="$READ_DIR/UA202013/UA202013.fastq.gz" SIZE=60m COV=0 ;;
    1) SAMPLE=MSU1 METHOD=targetasm_downsample READS="$READ_DIR/focal/Quesada_SQIIe_MSU1.fastq.gz" SIZE=90m COV=60 ;;
    2) SAMPLE=SC1982 METHOD=targetasm_downsample READS="$READ_DIR/focal/Quesada_SQIIe_SC1982.fastq.gz" SIZE=90m COV=60 ;;
    3) SAMPLE=OR502AA METHOD=targetasm_downsample READS="$READ_DIR/focal/Quesada_SQIIe_Phumuli.fastq.gz" SIZE=80m COV=60 ;;
    4) SAMPLE=MSU1 METHOD=targetasm_no_downsample READS="$READ_DIR/focal/Quesada_SQIIe_MSU1.fastq.gz" SIZE=90m COV=0 ;;
    5) SAMPLE=SC1982 METHOD=targetasm_no_downsample READS="$READ_DIR/focal/Quesada_SQIIe_SC1982.fastq.gz" SIZE=90m COV=0 ;;
    6) SAMPLE=OR502AA METHOD=targetasm_no_downsample READS="$READ_DIR/focal/Quesada_SQIIe_Phumuli.fastq.gz" SIZE=80m COV=0 ;;
esac
RUN_ID="$(basename "$READS" .fastq.gz)"
OUTDIR="$PROJECT_DATA/results/benchmarking/$SAMPLE/$METHOD"
TIMING="$OUTDIR/timing.tsv"
mkdir -p "$OUTDIR" "$SINGULARITY_CACHEDIR" "$SINGULARITY_TMPDIR"
trap 'rm -rf "$SINGULARITY_TMPDIR"' EXIT
cd "$OUTDIR"

printf "sample,reads,genome_size,target_coverage\n%s,%s,%s,%s\n" "$RUN_ID" "$READS" "$SIZE" "$COV" > samplesheet.csv
printf "step\tseconds\n" > "$TIMING"

run_step() {
    local step="$1" start=$(date +%s); shift
    "$@"
    printf "%s\t%s\n" "$step" "$(( $(date +%s) - start ))" >> "$TIMING"
}

run_step "copy_gx_db" flock "/scratch/${USER}_fcsgx.lock" bash -c '
    [[ -f "$1/.ready" ]] || { rm -rf "$1" && mkdir -p "$1" && cp "$2/fcs-gx/all".* "$1/" && touch "$1/.ready"; }
' _ "$LOCAL_DB" "$DB_ROOT"
run_step "targetasm" nextflow run "$PROJECT_DATA/software/targetasm/main.nf" \
    -c "$SCRIPT_DIR/benchmark.config" -profile singularity \
    --input samplesheet.csv --outdir "$OUTDIR" --gx_db "$LOCAL_DB" --tax_id 4762

awk -F'\t' 'NR > 1 {total += $2} END {print "Total\t" total}' "$TIMING" >> "$TIMING"
[[ "${RUN_ID}.fasta.gz" == "$SAMPLE.fasta.gz" ]] || ln -sfn "${RUN_ID}.fasta.gz" "$SAMPLE.fasta.gz"
