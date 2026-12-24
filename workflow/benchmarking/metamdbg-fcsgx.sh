#!/bin/bash
#SBATCH --job-name=benchmark_metamdbg_fcsgx
#SBATCH --partition=compute_partners
#SBATCH --qos=p_brc
#SBATCH --constraint=turin&epyc9655
#SBATCH --cpus-per-task=64
#SBATCH --mem=512G
#SBATCH --tmp=500G
#SBATCH --time=10-00:00:00
#SBATCH --array=0-3

set -euo pipefail
PROJECT_DATA="${PROJECT_DATA:-/share/callahanlabbio/$USER/downy}"
DB_ROOT="${DB_ROOT:-/share/callahanlabbio/$USER/db}"
LOCAL_DB="/scratch/${USER}_fcsgx_db"
IMAGES="$PROJECT_DATA/images"
FCSGX="$IMAGES/quay.io-biocontainers-ncbi-fcs-gx-0.5.5--h9948957_0.img"
READ_DIR="$PROJECT_DATA/results/read-filtering-screening/reads"
export SINGULARITY_BIND="/share/callahanlabbio,$LOCAL_DB" GX_NUM_CORES="$SLURM_CPUS_PER_TASK"

case "$SLURM_ARRAY_TASK_ID" in
    0) SAMPLE=UA202013 READS="$READ_DIR/UA202013/UA202013.fastq.gz" ;;
    1) SAMPLE=MSU1 READS="$READ_DIR/focal/Quesada_SQIIe_MSU1.fastq.gz" ;;
    2) SAMPLE=SC1982 READS="$READ_DIR/focal/Quesada_SQIIe_SC1982.fastq.gz" ;;
    3) SAMPLE=OR502AA READS="$READ_DIR/focal/Quesada_SQIIe_Phumuli.fastq.gz" ;;
esac

OUTDIR="$PROJECT_DATA/results/benchmarking/$SAMPLE/metamdbg_fcsgx"
ASSEMBLY="$OUTDIR/metaMDBG/contigs.fasta.gz"
TIMING="$OUTDIR/timing.tsv"
rm -rf "$OUTDIR/metaMDBG" "$OUTDIR/$SAMPLE.fasta.gz"
mkdir -p "$OUTDIR"
printf "step\tseconds\n" > "$TIMING"

run_step() {
    local step="$1" start=$(date +%s); shift
    "$@"
    printf "%s\t%s\n" "$step" "$(( $(date +%s) - start ))" >> "$TIMING"
}

run_step "assembly" singularity exec "$IMAGES/quay.io-biocontainers-metamdbg-1.2--h077b44d_0.img" \
    metaMDBG asm --out-dir "$OUTDIR/metaMDBG" --in-hifi "$READS" --threads "$SLURM_CPUS_PER_TASK"
run_step "copy_gx_db" flock "/scratch/${USER}_fcsgx.lock" bash -c '
    [[ -f "$1/.ready" ]] || { rm -rf "$1" && mkdir -p "$1" && cp "$2/fcs-gx/all".* "$1/" && touch "$1/.ready"; }
' _ "$LOCAL_DB" "$DB_ROOT"
run_step "screen" singularity exec "$FCSGX" run_gx.py --fasta "$ASSEMBLY" --tax-id 4762 --gx-db "$LOCAL_DB" --out-dir "$OUTDIR" --out-basename "$SAMPLE"
run_step "clean" bash -o pipefail -c '
    gzip -dc "$2" > "$3/input.fasta"
    singularity exec "$1" gx clean-genome --input "$3/input.fasta" --action-report "$3/$4.fcs_gx_report.txt" --output "$3/output.fasta"
    gzip -c "$3/output.fasta" > "$3/$4.fasta.gz"
' _ "$FCSGX" "$ASSEMBLY" "$OUTDIR" "$SAMPLE"

awk -F'\t' 'NR > 1 {total += $2} END {print "Total\t" total}' "$TIMING" >> "$TIMING"
