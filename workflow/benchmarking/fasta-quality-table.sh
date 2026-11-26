#!/bin/bash
#SBATCH --job-name=benchmark_qc
#SBATCH --partition=compute_partners
#SBATCH --qos=scavenger
#SBATCH --requeue  # scavenger can preempt; -resume below picks up finished tasks
#SBATCH --account=callahanlabbio_cpu
#SBATCH --cpus-per-task=8
#SBATCH --mem=48G
#SBATCH --time=2-00:00:00
#SBATCH --output=benchmark_qc_%j.out
# Writes data/benchmark_qc/quality_all_benchmarking.tsv (compleasm 0.2.7, Stramenopiles odb12,
# QUAST 5.3.0) and runtime.tsv for the 21 benchmark assemblies. Submit after every arm has finished.
set -euo pipefail
PROJECT_DATA="${PROJECT_DATA:-/share/callahanlabbio/yyang55/downy-benchmark}"
REPO_ROOT="${REPO_ROOT:-$PROJECT_DATA/downy-mildew-assemble}"
NXF_ENV=/share/callahanlabbio/yyang55/envs/nextflow25  # env/nextflow25.yml
export PATH="$NXF_ENV/bin:$PATH" JAVA_HOME="$NXF_ENV/lib/jvm" NXF_OFFLINE=true
export NXF_APPTAINER_CACHEDIR="$PROJECT_DATA/images" APPTAINER_BIND=/share/callahanlabbio

BENCHMARK_ROOT="${PROJECT_DATA}/results/benchmarking"
QC_DIR="${REPO_ROOT}/data/benchmark_qc"
INPUT_DIR="${QC_DIR}/fasta_inputs_all"

mkdir -p "${INPUT_DIR}"
find "${INPUT_DIR}" -type l -name '*.fasta.gz' -delete

# One final FASTA per <isolate>/<method>; deeper files are Nextflow work and intermediates.
find "${BENCHMARK_ROOT}" -mindepth 3 -maxdepth 3 -type f -name '*.fasta.gz' | sort |
while IFS= read -r fasta; do
    rel="${fasta#${BENCHMARK_ROOT}/}"
    sample="${rel%.fasta.gz}"
    safe_sample="$(printf '%s' "${sample}" | tr -c '[:alnum:]' '_' | sed 's/_\{1,\}/_/g; s/^_//; s/_$//')"
    ln -sfn "${fasta}" "${INPUT_DIR}/${safe_sample}.fasta.gz"
done

count=$(find "${INPUT_DIR}" -type l -name '*.fasta.gz' | wc -l | tr -d ' ')
echo "FASTA inputs: ${count}"
[[ "${count}" -eq 21 ]] || { echo "Expected 21 FASTA files." >&2; exit 1; }

awk -F'\t' -v OFS='\t' 'BEGIN {print "isolate", "method_id", "seconds"}
    $1 == "Total" {n = split(FILENAME, path, "/"); print path[n - 2], path[n - 1], $2}' \
    "${BENCHMARK_ROOT}"/*/*/timing.tsv > "${QC_DIR}/runtime.tsv"
[[ "$(wc -l < "${QC_DIR}/runtime.tsv")" -eq 22 ]] || { echo "Expected 21 finished runtimes." >&2; exit 1; }

mkdir -p "${PROJECT_DATA}/qc"
cd "${PROJECT_DATA}/qc"
nextflow run Yixuan39/targetasm -r 0.1.0 -main-script run_fasta_quality_table.nf \
    -profile apptainer \
    -resume \
    --fasta "${INPUT_DIR}/*.fasta.gz" \
    --output "${QC_DIR}/quality_all_benchmarking.tsv" \
    --quality_library /share/callahanlabbio/yyang55/downy-review-20261114/db/compleasm \
    --quality_lineage stramenopiles \
    --threads "${SLURM_CPUS_PER_TASK}" \
    --memory "32 GB"
