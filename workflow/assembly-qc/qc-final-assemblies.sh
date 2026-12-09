#!/bin/bash
#SBATCH --job-name=qc_final_assemblies
#SBATCH --partition=compute_partners
#SBATCH --qos=p_brc
#SBATCH --account=callahanlabbio_cpu
#SBATCH --cpus-per-task=32
#SBATCH --mem=64G
#SBATCH --time=04:00:00
#SBATCH --output=qc_final_assemblies_%j.out

set -euo pipefail
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="${REPO_ROOT:-$(cd -- "$SCRIPT_DIR/../.." && pwd)}"
export PROJECT_DATA="${PROJECT_DATA:-$HOME/project_data/downy}"
export DB_ROOT="${DB_ROOT:-$HOME/db}"
export CONTAINER_RUNTIME="${CONTAINER_RUNTIME:-$(command -v singularity >/dev/null 2>&1 && echo singularity || echo apptainer)}"

GENOME_DIR="${GENOME_DIR:-${PROJECT_DATA}/results/assembly-qc/nuclear}"
QC_DIR="${REPO_ROOT}/data/qc_final_assemblies"
INPUT_DIR="${QC_DIR}/fasta_inputs"
OUTPUT_TABLE="${QC_DIR}/quality_final_assemblies.tsv"
QUALITY_LIBRARY="${COMPLEASM_DB:-${DB_ROOT}/compleasm}"
NEXTFLOW_PROFILE="${NEXTFLOW_PROFILE:-$CONTAINER_RUNTIME}"
THREADS="${SLURM_CPUS_PER_TASK:-$(getconf _NPROCESSORS_ONLN)}"

mkdir -p "${INPUT_DIR}"
find "${INPUT_DIR}" -type l -name '*.fasta.gz' -delete

find -L "${GENOME_DIR}" -maxdepth 1 -type f -name '*.fasta.gz' | sort |
while IFS= read -r fasta; do
    ln -sfn "${fasta}" "${INPUT_DIR}/$(basename "${fasta}")"
done

count=$(find "${INPUT_DIR}" -type l -name '*.fasta.gz' | wc -l | tr -d ' ')
echo "FASTA inputs: ${count}"
[[ "${count}" -eq 4 ]] || { echo "Expected 4 mitochondrial-filtered assembly FASTA files." >&2; exit 1; }

PIPELINE="${TARGET_ASM_DIR:+${TARGET_ASM_DIR}/main.nf}"
if [[ -n "${PIPELINE}" ]]; then
    nextflow run "${PIPELINE}" \
        -profile "${NEXTFLOW_PROFILE}" \
        --fasta "${INPUT_DIR}/*.fasta.gz" \
        --output "${OUTPUT_TABLE}" \
        --quality_library "${QUALITY_LIBRARY}" \
        --quality_lineage stramenopiles \
        --qc_tool compleasm \
        --threads "${THREADS}"
else
    nextflow run Yixuan39/targetasm -r 0.1.0 \
        -profile "${NEXTFLOW_PROFILE}" \
        --fasta "${INPUT_DIR}/*.fasta.gz" \
        --output "${OUTPUT_TABLE}" \
        --quality_library "${QUALITY_LIBRARY}" \
        --quality_lineage stramenopiles \
        --qc_tool compleasm \
        --threads "${THREADS}"
fi
