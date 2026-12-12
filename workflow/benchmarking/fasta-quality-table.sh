#!/bin/bash
#SBATCH --job-name=benchmark_qc
#SBATCH --partition=compute_partners
#SBATCH --qos=p_brc
#SBATCH --account=callahanlabbio_cpu
#SBATCH --cpus-per-task=32
#SBATCH --mem=64G
#SBATCH --time=08:00:00
#SBATCH --output=benchmark_qc_%j.out
# Writes data/benchmark_qc/quality_all_benchmarking.tsv (compleasm 0.2.10, Stramenopiles odb12,
# QUAST 5.3.0) and runtime.tsv for the 23 benchmark assemblies. Submit after every arm has finished.
set -euo pipefail
PROJECT_DATA="${PROJECT_DATA:-/share/callahanlabbio/yyang55/downy-benchmark}"
REPO_ROOT="${REPO_ROOT:-$PROJECT_DATA/downy-mildew-assemble}"
NXF_ENV="${NXF_ENV:-/share/callahanlabbio/yyang55/envs/nextflow25}"  # env/nextflow25.yml
unset APPTAINER_CACHEDIR APPTAINER_TMPDIR
export PATH="$NXF_ENV/bin:$PATH" JAVA_HOME="$NXF_ENV/lib/jvm" NXF_OFFLINE=true
export NXF_HOME="$PROJECT_DATA/qc/nxf_bench_${SLURM_JOB_ID:-local}"
export NXF_SINGULARITY_CACHEDIR="$PROJECT_DATA/images"
export SINGULARITY_CACHEDIR="$PROJECT_DATA/.singularity_cache"
export SINGULARITY_TMPDIR="$PROJECT_DATA/qc/stmp_bench_${SLURM_JOB_ID:-local}"
export SINGULARITY_BIND=/share/callahanlabbio
PIPELINE="${TARGET_ASM_MAIN:-$PROJECT_DATA/software/targetasm/main.nf}"
[[ -f "$PIPELINE" ]] || PIPELINE="Yixuan39/targetasm"

BENCHMARK_ROOT="${PROJECT_DATA}/results/benchmarking"
OOMYCETE_DIRS=(
    "${BENCHMARK_ROOT}/MSU1"
    "${BENCHMARK_ROOT}/OR502AA"
    "${BENCHMARK_ROOT}/SC1982"
    "${BENCHMARK_ROOT}/UA202013"
)
QC_DIR="${REPO_ROOT}/data/benchmark_qc"
INPUT_DIR="${QC_DIR}/fasta_inputs_all"

mkdir -p "${INPUT_DIR}" "${SINGULARITY_CACHEDIR}" "${SINGULARITY_TMPDIR}"
find "${INPUT_DIR}" -type l -name '*.fasta.gz' -delete

# One final FASTA per <isolate>/<method>; deeper files are Nextflow work and intermediates.
find "${OOMYCETE_DIRS[@]}" -mindepth 2 -maxdepth 2 -type f -name '*.fasta.gz' | sort |
while IFS= read -r fasta; do
    rel="${fasta#${BENCHMARK_ROOT}/}"
    sample="${rel%.fasta.gz}"
    safe_sample="$(printf '%s' "${sample}" | tr -c '[:alnum:]' '_' | sed 's/_\{1,\}/_/g; s/^_//; s/_$//')"
    ln -sfn "${fasta}" "${INPUT_DIR}/${safe_sample}.fasta.gz"
done

count=$(find "${INPUT_DIR}" -type l -name '*.fasta.gz' | wc -l | tr -d ' ')
echo "FASTA inputs: ${count}"
[[ "${count}" -eq 23 ]] || { echo "Expected 23 FASTA files." >&2; exit 1; }

awk -F'\t' -v OFS='\t' 'BEGIN {print "isolate", "method_id", "seconds"}
    $1 == "Total" {n = split(FILENAME, path, "/"); print path[n - 2], path[n - 1], $2}' \
    "${BENCHMARK_ROOT}"/{MSU1,OR502AA,SC1982,UA202013}/*/timing.tsv > "${QC_DIR}/runtime.tsv"
[[ "$(wc -l < "${QC_DIR}/runtime.tsv")" -eq 24 ]] || { echo "Expected 23 finished runtimes." >&2; exit 1; }

RUN_DIR="${PROJECT_DATA}/qc/bench_qc_${SLURM_JOB_ID:-local}"
rm -rf "${RUN_DIR}"
mkdir -p "${RUN_DIR}"
trap 'rm -rf "${RUN_DIR}" "${NXF_HOME}" "${SINGULARITY_TMPDIR}"' EXIT
cd "${RUN_DIR}"
nextflow run "${PIPELINE}" \
    -profile singularity \
    --fasta "${INPUT_DIR}/*.fasta.gz" \
    --output "${QC_DIR}/quality_all_benchmarking.tsv" \
    --quality_library "${COMPLEASM_DB:-/share/callahanlabbio/yyang55/downy-review-20261114/db/compleasm}" \
    --quality_lineage stramenopiles \
    --qc_tool compleasm \
    --threads "${QC_THREADS:-8}"
