#!/bin/bash
#SBATCH --job-name=benchmark_metamdbg_fcsgx
#SBATCH --partition=compute_partners
#SBATCH --qos=p_brc
#SBATCH --account=callahanlabbio_cpu
#SBATCH --constraint=turin&epyc9655
#SBATCH --cpus-per-task=64
#SBATCH --mem=512G
#SBATCH --tmp=500G
#SBATCH --time=10-00:00:00
#SBATCH --array=0-3
#SBATCH --output=benchmark_metamdbg_fcsgx_%A_%a.out
# targetasm 0.1.0's first round alone: metaMDBG 1.2 on all reads, then the FCS-GX screen and clean of
# hifiasm-fcsgx.sh, with targetasm 0.1.0's images and commands. Submit after fetch-inputs.sh.
set -euo pipefail
PROJECT_DATA="${PROJECT_DATA:-/share/callahanlabbio/yyang55/downy-benchmark}"
GX_DB="${GX_DB:-/share/callahanlabbio/yyang55/downy-review-20261114/db/fcs-gx/all}"  # 2023-01-24, verified 2026-11-14
LOCAL_DB="${LOCAL_DB:-/scratch/${USER}_${SLURM_JOB_ID:-0}_${SLURM_ARRAY_TASK_ID:-0}_gx}"  # node-local copy of GX_DB
IMAGES="$PROJECT_DATA/images"
FCSGX="$IMAGES/quay.io-biocontainers-ncbi-fcs-gx-0.5.5--h9948957_0.img"
export SINGULARITY_BIND="/share/callahanlabbio,${LOCAL_DB}" GX_NUM_CORES="$SLURM_CPUS_PER_TASK"
CONTAINER_BIN="${CONTAINER_BIN:-$(command -v singularity >/dev/null 2>&1 && echo singularity || echo apptainer)}"
READ_DIR="$PROJECT_DATA/results/read-filtering-screening/reads"

case "$SLURM_ARRAY_TASK_ID" in
    0) SAMPLE=UA202013 READS="$READ_DIR/UA202013/UA202013.fastq.gz" ;;
    1) SAMPLE=MSU1 READS="$READ_DIR/focal/Quesada_SQIIe_MSU1.fastq.gz" ;;
    2) SAMPLE=SC1982 READS="$READ_DIR/focal/Quesada_SQIIe_SC1982.fastq.gz" ;;
    3) SAMPLE=OR502AA READS="$READ_DIR/focal/Quesada_SQIIe_Phumuli.fastq.gz" ;;
esac

OUTDIR="${PROJECT_DATA}/results/benchmarking/${SAMPLE}/metamdbg_fcsgx"
ASSEMBLY="${OUTDIR}/metaMDBG/contigs.fasta.gz"
TIMING="${OUTDIR}/timing.tsv"
rm -rf "${OUTDIR}/metaMDBG" "${OUTDIR}/${SAMPLE}.fasta.gz"
mkdir -p "${OUTDIR}" "${LOCAL_DB}"
printf "step\tseconds\n" > "${TIMING}"

run_step() {
    local step="$1" start
    shift
    echo "[$(date '+%F %T')] ${step}"
    start=$(date +%s)
    "$@"
    printf "%s\t%s\n" "${step}" "$(( $(date +%s) - start ))" >> "${TIMING}"
}

run_step "assembly" \
    "${CONTAINER_BIN}" exec "${IMAGES}/quay.io-biocontainers-metamdbg-1.2--h077b44d_0.img" \
    metaMDBG asm --out-dir "${OUTDIR}/metaMDBG" --in-hifi "${READS}" --threads "${SLURM_CPUS_PER_TASK}"

# FCS-GX reads its 470 GB database at random, so screening from /share ran at the speed of whatever
# the node had cached (95 s to 5 h for one assembly). Every FCS-GX arm screens a node-local copy and
# counts the copy in its runtime.
trap 'rm -rf "${LOCAL_DB}"' EXIT
run_step "copy_gx_db" bash -c 'mkdir -p "$2" && cp "$1".* "$2"/' _ "${GX_DB}" "${LOCAL_DB}"

run_step "screen" \
    "${CONTAINER_BIN}" exec "${FCSGX}" run_gx.py \
        --fasta "${ASSEMBLY}" --tax-id 4762 --gx-db "${LOCAL_DB}" \
        --out-dir "${OUTDIR}" --out-basename "${SAMPLE}"

run_step "clean" \
    bash -o pipefail -c '
        gzip -dc "$2" > "$3/input.fasta"
        "$5" exec "$1" gx clean-genome --input "$3/input.fasta" \
            --action-report "$3/$4.fcs_gx_report.txt" --output "$3/output.fasta"
        gzip -c "$3/output.fasta" > "$3/$4.fasta.gz"
    ' _ "${FCSGX}" "${ASSEMBLY}" "${OUTDIR}" "${SAMPLE}" "${CONTAINER_BIN}"

awk -F'\t' 'NR > 1 {total += $2} END {print "Total\t" total}' "${TIMING}" >> "${TIMING}"
echo "Done: ${OUTDIR}/${SAMPLE}.fasta.gz"
