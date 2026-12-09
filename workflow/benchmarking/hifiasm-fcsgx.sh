#!/bin/bash
#SBATCH --job-name=benchmark_hifiasm_fcsgx
#SBATCH --partition=compute_partners
#SBATCH --qos=p_brc
#SBATCH --account=callahanlabbio_cpu
#SBATCH --constraint=turin&epyc9655
#SBATCH --cpus-per-task=64
#SBATCH --mem=512G
#SBATCH --tmp=500G
#SBATCH --time=10-00:00:00
#SBATCH --array=0-3
#SBATCH --output=benchmark_hifiasm_fcsgx_%A_%a.out
# Screens and cleans the hifiasm assembly with the FCS-GX image, database, taxon and commands of
# targetasm 0.1.0. Runtime is the hifiasm Total plus the steps below. Submit after hifiasm.sh finishes.
set -euo pipefail
PROJECT_DATA="${PROJECT_DATA:-/share/callahanlabbio/yyang55/downy-benchmark}"
GX_DB="${GX_DB:-/share/callahanlabbio/yyang55/downy-review-20261114/db/fcs-gx/all}"  # 2023-01-24, verified 2026-11-14
LOCAL_DB="${LOCAL_DB:-/scratch/${USER}_${SLURM_JOB_ID:-0}_${SLURM_ARRAY_TASK_ID:-0}_gx}"  # node-local copy of GX_DB
FCSGX="$PROJECT_DATA/images/quay.io-biocontainers-ncbi-fcs-gx-0.5.5--h9948957_0.img"
export SINGULARITY_BIND="/share/callahanlabbio,${LOCAL_DB}" GX_NUM_CORES="$SLURM_CPUS_PER_TASK"
CONTAINER_BIN="${CONTAINER_BIN:-$(command -v singularity >/dev/null 2>&1 && echo singularity || echo apptainer)}"
SAMPLES=(UA202013 MSU1 SC1982 OR502AA)
SAMPLE="${SAMPLES[$SLURM_ARRAY_TASK_ID]}"
ASSEMBLY="${PROJECT_DATA}/results/benchmarking/${SAMPLE}/hifiasm/${SAMPLE}.fasta.gz"
OUTDIR="${PROJECT_DATA}/results/benchmarking/${SAMPLE}/hifiasm_fcsgx"
TIMING="${OUTDIR}/timing.tsv"

hifiasm_seconds="$(awk -F'\t' '$1 == "Total" {print $2}' "$(dirname "${ASSEMBLY}")/timing.tsv")"
[[ -n "${hifiasm_seconds}" ]] || { echo "hifiasm has not finished: $(dirname "${ASSEMBLY}")" >&2; exit 1; }
mkdir -p "${OUTDIR}"
printf "step\tseconds\nhifiasm\t%s\n" "${hifiasm_seconds}" > "${TIMING}"

run_step() {
    local step="$1" start
    shift
    echo "[$(date '+%F %T')] ${step}"
    start=$(date +%s)
    "$@"
    printf "%s\t%s\n" "${step}" "$(( $(date +%s) - start ))" >> "${TIMING}"
}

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
