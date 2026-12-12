#!/bin/bash
#SBATCH --job-name=benchmark_targetasm
#SBATCH --partition=compute_partners
#SBATCH --qos=p_brc
#SBATCH --account=callahanlabbio_cpu
#SBATCH --constraint=turin&epyc9655
#SBATCH --cpus-per-task=64
#SBATCH --mem=512G
#SBATCH --tmp=500G
#SBATCH --time=24:00:00
#SBATCH --array=0-6
#SBATCH --output=benchmark_targetasm_%A_%a.out
# targetasm 0.1.0 under Nextflow 25.10.2 with native Hazel Singularity and the local executor inside this allocation.
# Submit after fetch-inputs.sh.
set -euo pipefail
PROJECT_DATA="${PROJECT_DATA:-/share/callahanlabbio/yyang55/downy-benchmark}"
GX_DB="${GX_DB:-/share/callahanlabbio/yyang55/downy-review-20261114/db/fcs-gx/all}"  # 2023-01-24, verified 2026-11-14
LOCAL_DB="${LOCAL_DB:-/scratch/${USER}_${SLURM_JOB_ID:-0}_${SLURM_ARRAY_TASK_ID:-0}_gx}"  # node-local NVMe copy of GX_DB
NXF_ENV="${NXF_ENV:-/share/callahanlabbio/yyang55/envs/nextflow25}"  # env/nextflow25.yml
export PATH="$NXF_ENV/bin:$PATH" JAVA_HOME="$NXF_ENV/lib/jvm" NXF_OFFLINE=true
export NXF_HOME="/scratch/${USER}_${SLURM_JOB_ID:-0}_${SLURM_ARRAY_TASK_ID:-0}_nxf"
export NXF_SINGULARITY_CACHEDIR="$PROJECT_DATA/images"
export SINGULARITY_CACHEDIR="$PROJECT_DATA/.singularity_cache"
export SINGULARITY_TMPDIR="/scratch/${USER}_${SLURM_JOB_ID:-0}_${SLURM_ARRAY_TASK_ID:-0}_stmp"
export SINGULARITY_BIND="/share/callahanlabbio,${LOCAL_DB}"
PIPELINE="${TARGET_ASM_MAIN:-$PROJECT_DATA/software/targetasm/main.nf}"
THREADS="$SLURM_CPUS_PER_TASK"
READ_DIR="$PROJECT_DATA/results/read-filtering-screening/reads"

case "$SLURM_ARRAY_TASK_ID" in
    0) SAMPLE=UA202013 METHOD=targetasm_no_downsample READS="$READ_DIR/UA202013/UA202013.fastq.gz" GENOME_SIZE=60m TARGET_COV=0 ;;
    1) SAMPLE=MSU1 METHOD=targetasm_downsample READS="$READ_DIR/focal/Quesada_SQIIe_MSU1.fastq.gz" GENOME_SIZE=90m TARGET_COV=60 ;;
    2) SAMPLE=SC1982 METHOD=targetasm_downsample READS="$READ_DIR/focal/Quesada_SQIIe_SC1982.fastq.gz" GENOME_SIZE=90m TARGET_COV=60 ;;
    3) SAMPLE=OR502AA METHOD=targetasm_downsample READS="$READ_DIR/focal/Quesada_SQIIe_Phumuli.fastq.gz" GENOME_SIZE=80m TARGET_COV=60 ;;
    4) SAMPLE=MSU1 METHOD=targetasm_no_downsample READS="$READ_DIR/focal/Quesada_SQIIe_MSU1.fastq.gz" GENOME_SIZE=90m TARGET_COV=0 ;;
    5) SAMPLE=SC1982 METHOD=targetasm_no_downsample READS="$READ_DIR/focal/Quesada_SQIIe_SC1982.fastq.gz" GENOME_SIZE=90m TARGET_COV=0 ;;
    6) SAMPLE=OR502AA METHOD=targetasm_no_downsample READS="$READ_DIR/focal/Quesada_SQIIe_Phumuli.fastq.gz" GENOME_SIZE=80m TARGET_COV=0 ;;
esac
RUN_ID="$(basename "${READS}" .fastq.gz)"
FINAL_NAME="${RUN_ID}.fasta.gz"

OUTDIR="${PROJECT_DATA}/results/benchmarking/${SAMPLE}/${METHOD}"
TIMING="${OUTDIR}/timing.tsv"
rm -rf "${OUTDIR}/work" "${OUTDIR}/.nextflow"* "${OUTDIR}/fcs_gx" "${OUTDIR}/pipeline_info" "${OUTDIR}/${FINAL_NAME}" "${OUTDIR}/${SAMPLE}.fasta.gz"
mkdir -p "${OUTDIR}" "${SINGULARITY_TMPDIR}"
cd "${OUTDIR}"  # each run gets its own Nextflow launch and work directory
printf "step\tseconds\n" > "${TIMING}"

SAMPLESHEET="${OUTDIR}/samplesheet.csv"
printf "sample,reads,genome_size,target_coverage\n%s,%s,%s,%s\n" "${RUN_ID}" "${READS}" "${GENOME_SIZE}" "${TARGET_COV}" > "${SAMPLESHEET}"

run_step() {
    local step="$1" start
    shift
    echo "[$(date '+%F %T')] ${step}"
    start=$(date +%s)
    "$@"
    printf "%s\t%s\n" "${step}" "$(( $(date +%s) - start ))" >> "${TIMING}"
}

target_asm_args=(
    nextflow run "${PIPELINE}"
    -profile singularity
    --input "${SAMPLESHEET}"
    --outdir "${OUTDIR}"
    --gx_db "${LOCAL_DB}"
    --tax_id 4762
    --hifiasm_option "-l 2"
    --threads "${THREADS}"
    --fcs_gx_memory "500 GB"
    --rasusa_seed 2025
)

# FCS-GX reads its 470 GB database at random, so screening from /share ran at the speed of whatever
# the node had cached (95 s to 5 h for one assembly). Every FCS-GX arm screens a node-local NVMe copy
# and counts the copy in its runtime.
trap 'rm -rf "${LOCAL_DB}" "${SINGULARITY_TMPDIR}" "${NXF_HOME}"' EXIT
run_step "copy_gx_db" bash -c 'mkdir -p "$2" && cp "$1".* "$2"/' _ "${GX_DB}" "${LOCAL_DB}"
run_step "targetasm" "${target_asm_args[@]}"

if [[ ! -s "${FINAL_NAME}" ]]; then
    echo "Expected final targetasm assembly was not created: ${OUTDIR}/${FINAL_NAME}" >&2
    exit 1
fi
awk -F'\t' 'NR > 1 {total += $2} END {print "Total\t" total}' "${TIMING}" >> "${TIMING}"
[[ "${FINAL_NAME}" == "${SAMPLE}.fasta.gz" ]] || ln -sfn "${FINAL_NAME}" "${SAMPLE}.fasta.gz"
echo "Done: ${OUTDIR}/${SAMPLE}.fasta.gz"
