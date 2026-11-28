#!/bin/bash
#SBATCH --job-name=benchmark_targetasm
#SBATCH --partition=compute_partners
#SBATCH --qos=p_brc
#SBATCH --account=callahanlabbio_cpu
#SBATCH --constraint=turin&epyc9655
#SBATCH --cpus-per-task=64
#SBATCH --mem=512G
#SBATCH --tmp=500G
#SBATCH --time=10-00:00:00
#SBATCH --array=0-6
#SBATCH --output=benchmark_targetasm_%A_%a.out
# targetasm 0.1.0 under Nextflow 25.10.2, with the local executor inside this allocation.
# Submit after fetch-inputs.sh.
set -euo pipefail
PROJECT_DATA="${PROJECT_DATA:-/share/callahanlabbio/yyang55/downy-benchmark}"
GX_DB="${GX_DB:-/share/callahanlabbio/yyang55/downy-review-20261114/db/fcs-gx/all}"  # 2023-01-24, verified 2026-11-14
LOCAL_DB="${LOCAL_DB:-/scratch/${USER}_${SLURM_JOB_ID:-0}_${SLURM_ARRAY_TASK_ID:-0}_gx}"  # node-local copy of GX_DB
NXF_ENV=/share/callahanlabbio/yyang55/envs/nextflow25  # env/nextflow25.yml
export PATH="$NXF_ENV/bin:$PATH" JAVA_HOME="$NXF_ENV/lib/jvm" NXF_OFFLINE=true
export NXF_APPTAINER_CACHEDIR="$PROJECT_DATA/images" APPTAINER_BIND="/share/callahanlabbio,${LOCAL_DB}"
THREADS="$SLURM_CPUS_PER_TASK"
READ_DIR="$PROJECT_DATA/results/read-filtering-screening/reads"

case "$SLURM_ARRAY_TASK_ID" in
    0) SAMPLE=UA202013 METHOD=targetasm_no_downsample READS="$READ_DIR/UA202013/UA202013.fastq.gz" TARGET_BASES= ;;
    1) SAMPLE=MSU1 METHOD=targetasm_downsample READS="$READ_DIR/focal/Quesada_SQIIe_MSU1.fastq.gz" TARGET_BASES=5400000000 ;;
    2) SAMPLE=SC1982 METHOD=targetasm_downsample READS="$READ_DIR/focal/Quesada_SQIIe_SC1982.fastq.gz" TARGET_BASES=5400000000 ;;
    3) SAMPLE=OR502AA METHOD=targetasm_downsample READS="$READ_DIR/focal/Quesada_SQIIe_Phumuli.fastq.gz" TARGET_BASES=4800000000 ;;
    4) SAMPLE=MSU1 METHOD=targetasm_no_downsample READS="$READ_DIR/focal/Quesada_SQIIe_MSU1.fastq.gz" TARGET_BASES= ;;
    5) SAMPLE=SC1982 METHOD=targetasm_no_downsample READS="$READ_DIR/focal/Quesada_SQIIe_SC1982.fastq.gz" TARGET_BASES= ;;
    6) SAMPLE=OR502AA METHOD=targetasm_no_downsample READS="$READ_DIR/focal/Quesada_SQIIe_Phumuli.fastq.gz" TARGET_BASES= ;;
esac
FINAL_NAME="$(basename "${READS}" .fastq.gz).fasta.gz"  # targetasm names its output after the reads

OUTDIR="${PROJECT_DATA}/results/benchmarking/${SAMPLE}/${METHOD}"
TIMING="${OUTDIR}/timing.tsv"
rm -rf "${OUTDIR}/work" "${OUTDIR}/.nextflow"* "${OUTDIR}/${FINAL_NAME}" "${OUTDIR}/${SAMPLE}.fasta.gz"
mkdir -p "${OUTDIR}"
cd "${OUTDIR}"  # each run gets its own Nextflow launch and work directory
printf "step\tseconds\n" > "${TIMING}"

run_step() {
    local step="$1" start
    shift
    echo "[$(date '+%F %T')] ${step}"
    start=$(date +%s)
    "$@"
    printf "%s\t%s\n" "${step}" "$(( $(date +%s) - start ))" >> "${TIMING}"
}

target_asm_args=(
    nextflow run Yixuan39/targetasm -r 0.1.0
    -profile apptainer
    --reads "${READS}"
    --outdir "${OUTDIR}"
    --gx_db "${LOCAL_DB}"  # a directory: a bare prefix stages as a dangling link; run_gx.py finds all.gxi in it
    --tax_id 4762
    --hifiasm_option "-l 2"
    --threads "${THREADS}"
    --fcs_gx_memory "500 GB"
    --rasusa_seed 2025
)
if [[ -n "${TARGET_BASES}" ]]; then
    target_asm_args+=(--target_bases "${TARGET_BASES}")
fi

# FCS-GX reads its 470 GB database at random, so screening from /share ran at the speed of whatever
# the node had cached (95 s to 5 h for one assembly). Every FCS-GX arm screens a node-local copy and
# counts the copy in its runtime.
trap 'rm -rf "${LOCAL_DB}"' EXIT
run_step "copy_gx_db" bash -c 'mkdir -p "$2" && cp "$1".* "$2"/' _ "${GX_DB}" "${LOCAL_DB}"
run_step "targetasm" "${target_asm_args[@]}"

if [[ ! -s "${FINAL_NAME}" ]]; then
    echo "Expected final targetasm assembly was not created: ${OUTDIR}/${FINAL_NAME}" >&2
    exit 1
fi
awk -F'\t' 'NR > 1 {total += $2} END {print "Total\t" total}' "${TIMING}" >> "${TIMING}"
[[ "${FINAL_NAME}" == "${SAMPLE}.fasta.gz" ]] || ln -sfn "${FINAL_NAME}" "${SAMPLE}.fasta.gz"
echo "Done: ${OUTDIR}/${SAMPLE}.fasta.gz"
