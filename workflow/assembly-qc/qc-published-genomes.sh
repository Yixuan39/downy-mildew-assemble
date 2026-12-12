#!/bin/bash
#SBATCH --job-name=qc_published_genomes
#SBATCH --partition=compute_partners
#SBATCH --qos=p_brc
#SBATCH --account=callahanlabbio_cpu
#SBATCH --cpus-per-task=32
#SBATCH --mem=64G
#SBATCH --time=06:00:00
#SBATCH --output=qc_published_genomes_%j.out

set -euo pipefail
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
export PROJECT_DATA="${PROJECT_DATA:-/share/callahanlabbio/yyang55/downy-benchmark}"
if [[ -d "$PROJECT_DATA/downy-mildew-assemble" ]]; then
    DEFAULT_REPO="$PROJECT_DATA/downy-mildew-assemble"
else
    DEFAULT_REPO="$(cd -- "$SCRIPT_DIR/../.." && pwd)"
fi
REPO_ROOT="${REPO_ROOT:-$DEFAULT_REPO}"
export DB_ROOT="${DB_ROOT:-/share/callahanlabbio/yyang55/downy-review-20261114/db}"
NXF_ENV="${NXF_ENV:-/share/callahanlabbio/yyang55/envs/nextflow25}"
if [[ -d "$NXF_ENV/bin" ]]; then
    export PATH="$NXF_ENV/bin:$PATH" JAVA_HOME="$NXF_ENV/lib/jvm" NXF_OFFLINE=true
fi
unset APPTAINER_CACHEDIR APPTAINER_TMPDIR
export CONTAINER_RUNTIME="${CONTAINER_RUNTIME:-$(command -v singularity >/dev/null 2>&1 && echo singularity || echo apptainer)}"
export NXF_SINGULARITY_CACHEDIR="$PROJECT_DATA/images"
export SINGULARITY_CACHEDIR="$PROJECT_DATA/.singularity_cache"
export SINGULARITY_BIND="/share/callahanlabbio"
TARGET_ASM_DIR="${TARGET_ASM_DIR:-$PROJECT_DATA/software/targetasm}"

GENOME_DIR="${GENOME_DIR:-${PROJECT_DATA}/inputs/reference-genomes}"
QC_DIR="${REPO_ROOT}/data/qc_published_genomes"
INPUT_DIR="${QC_DIR}/fasta_inputs"
OUTPUT_TABLE="${QC_DIR}/quality_published_genomes.tsv"
BUSCO_OUTPUT_TABLE="${QC_DIR}/busco_published_genomes.tsv"
QUALITY_LIBRARY="${COMPLEASM_DB:-${DB_ROOT}/compleasm}"
BUSCO_LIBRARY="${BUSCO_DB:-${PROJECT_DATA}/gb_revision/busco_downloads}"
NEXTFLOW_PROFILE="${NEXTFLOW_PROFILE:-$CONTAINER_RUNTIME}"
THREADS="${QC_THREADS:-8}"

mkdir -p "${INPUT_DIR}"
find "${INPUT_DIR}" -type l -name '*.fasta.gz' -delete

find -L "${GENOME_DIR}" -maxdepth 1 -type f \( -name '*.fna.gz' -o -name '*.fasta.gz' \) | sort |
while IFS= read -r fasta; do
    base="$(basename "${fasta}")"
    sample="${base%.fna.gz}"
    sample="${sample%.fasta.gz}"
    ln -sfn "${fasta}" "${INPUT_DIR}/${sample}.fasta.gz"
done

count=$(find "${INPUT_DIR}" -type l -name '*.fasta.gz' | wc -l | tr -d ' ')
echo "FASTA inputs: ${count}"
[[ "${count}" -eq 11 ]] || { echo "Expected 11 original genome FASTA files." >&2; exit 1; }

RUN_DIR="${PROJECT_DATA}/qc/published_genomes_${SLURM_JOB_ID:-local}"
export NXF_HOME="${RUN_DIR}/nxf_home"
export SINGULARITY_TMPDIR="${RUN_DIR}/stmp"
mkdir -p "${RUN_DIR}" "${SINGULARITY_CACHEDIR}" "${SINGULARITY_TMPDIR}"
trap 'rm -rf "${RUN_DIR}"' EXIT
cd "${RUN_DIR}"

PIPELINE="${TARGET_ASM_DIR:+${TARGET_ASM_DIR}/main.nf}"
if [[ -n "${PIPELINE}" && -f "${PIPELINE}" ]]; then
    nextflow run "${PIPELINE}" \
        -profile "${NEXTFLOW_PROFILE}" \
        --fasta "${INPUT_DIR}/*.fasta.gz" \
        --output "${OUTPUT_TABLE}" \
        --quality_library "${QUALITY_LIBRARY}" \
        --quality_lineage stramenopiles \
        --qc_tool compleasm \
        --threads "${THREADS}"
    if [[ -d "${BUSCO_LIBRARY}" ]]; then
        nextflow run "${PIPELINE}" \
            -profile "${NEXTFLOW_PROFILE}" \
            --fasta "${INPUT_DIR}/*.fasta.gz" \
            --output "${BUSCO_OUTPUT_TABLE}" \
            --quality_library "${BUSCO_LIBRARY}" \
            --quality_lineage stramenopiles_odb12 \
            --qc_tool busco \
            --threads "${THREADS}"
    fi
else
    nextflow run Yixuan39/targetasm -r 0.1.0 \
        -profile "${NEXTFLOW_PROFILE}" \
        --fasta "${INPUT_DIR}/*.fasta.gz" \
        --output "${OUTPUT_TABLE}" \
        --quality_library "${QUALITY_LIBRARY}" \
        --quality_lineage stramenopiles \
        --qc_tool compleasm \
        --threads "${THREADS}"
    if [[ -d "${BUSCO_LIBRARY}" ]]; then
        nextflow run Yixuan39/targetasm -r 0.1.0 \
            -profile "${NEXTFLOW_PROFILE}" \
            --fasta "${INPUT_DIR}/*.fasta.gz" \
            --output "${BUSCO_OUTPUT_TABLE}" \
            --quality_library "${BUSCO_LIBRARY}" \
            --quality_lineage stramenopiles_odb12 \
            --qc_tool busco \
            --threads "${THREADS}"
    fi
fi
