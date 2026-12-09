#!/bin/bash
#SBATCH --job-name=benchmark_hifiasm
#SBATCH --partition=compute_partners
#SBATCH --qos=p_brc
#SBATCH --account=callahanlabbio_cpu
#SBATCH --constraint=turin&epyc9655
#SBATCH --cpus-per-task=64
#SBATCH --mem=500G
#SBATCH --time=10-00:00:00
#SBATCH --array=0-3
#SBATCH --output=benchmark_hifiasm_%A_%a.out
# hifiasm with targetasm 0.1.0's hifiasm and gfatools images. Submit after fetch-inputs.sh.
set -euo pipefail
PROJECT_DATA="${PROJECT_DATA:-/share/callahanlabbio/yyang55/downy-benchmark}"
IMAGES="$PROJECT_DATA/images"
export SINGULARITY_BIND=/share/callahanlabbio
CONTAINER_BIN="${CONTAINER_BIN:-$(command -v singularity >/dev/null 2>&1 && echo singularity || echo apptainer)}"
THREADS="$SLURM_CPUS_PER_TASK"

case "$SLURM_ARRAY_TASK_ID" in
    0) SAMPLE=UA202013 READS="$PROJECT_DATA/results/read-filtering-screening/reads/UA202013/UA202013.fastq.gz" ;;
    1) SAMPLE=MSU1 READS="$PROJECT_DATA/results/read-filtering-screening/reads/focal/Quesada_SQIIe_MSU1.fastq.gz" ;;
    2) SAMPLE=SC1982 READS="$PROJECT_DATA/results/read-filtering-screening/reads/focal/Quesada_SQIIe_SC1982.fastq.gz" ;;
    3) SAMPLE=OR502AA READS="$PROJECT_DATA/results/read-filtering-screening/reads/focal/Quesada_SQIIe_Phumuli.fastq.gz" ;;
esac

OUTDIR="${PROJECT_DATA}/results/benchmarking/${SAMPLE}/hifiasm"
TIMING="${OUTDIR}/timing.tsv"
mkdir -p "${OUTDIR}"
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
    "${CONTAINER_BIN}" exec "${IMAGES}/quay.io-biocontainers-hifiasm-0.25.0--h5ca1c30_0.img" \
    hifiasm -t "${THREADS}" -l 2 --primary -o "${OUTDIR}/${SAMPLE}" "${READS}"

run_step "gfa_to_fasta" \
    bash -o pipefail -c '"$4" exec "$1" gfatools gfa2fa "$2" | gzip > "$3"' _ \
        "${IMAGES}/quay.io-biocontainers-gfatools-0.5.5--h577a1d6_0.img" \
        "${OUTDIR}/${SAMPLE}.p_ctg.gfa" \
        "${OUTDIR}/${SAMPLE}.fasta.gz" \
        "${CONTAINER_BIN}"

awk -F'\t' 'NR > 1 {total += $2} END {print "Total\t" total}' "${TIMING}" >> "${TIMING}"
echo "Done: ${OUTDIR}/${SAMPLE}.fasta.gz"
