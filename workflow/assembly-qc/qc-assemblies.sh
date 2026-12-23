#!/bin/bash
#SBATCH --job-name=qc_assemblies
#SBATCH --partition=compute_partners
#SBATCH --qos=p_brc
#SBATCH --cpus-per-task=32
#SBATCH --mem=64G
#SBATCH --time=08:00:00

set -euo pipefail
REPO_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)"
PROJECT_DATA="${PROJECT_DATA:-/share/callahanlabbio/$USER/downy}"
DB_ROOT="${DB_ROOT:-/share/callahanlabbio/$USER/db}"
PIPELINE="$PROJECT_DATA/software/targetasm/main.nf"
export SINGULARITY_CACHEDIR="$PROJECT_DATA/.singularity_cache" SINGULARITY_TMPDIR="$PROJECT_DATA/.singularity_tmp" NXF_SINGULARITY_CACHEDIR="$PROJECT_DATA/images"
mkdir -p "$SINGULARITY_CACHEDIR" "$SINGULARITY_TMPDIR"

nextflow run "$PIPELINE" -profile singularity -w "$PROJECT_DATA/qc/work" \
    --fasta "$PROJECT_DATA/results/assembly-qc/nuclear/*.fasta.gz" \
    --output "$REPO_ROOT/data/qc_final_assemblies/quality_final_assemblies.tsv" \
    --quality_library "$DB_ROOT/compleasm" --quality_lineage stramenopiles --qc_tool compleasm

nextflow run "$PIPELINE" -profile singularity -w "$PROJECT_DATA/qc/work" \
    --fasta "$PROJECT_DATA/results/assembly-qc/nuclear/*.fasta.gz" \
    --output "$REPO_ROOT/data/qc_final_assemblies/busco_final_assemblies.tsv" \
    --quality_library "$DB_ROOT/busco_downloads" --quality_lineage stramenopiles_odb12 --qc_tool busco

nextflow run "$PIPELINE" -profile singularity -w "$PROJECT_DATA/qc/work" \
    --fasta "$PROJECT_DATA/inputs/reference-genomes/*.fna.gz" \
    --output "$REPO_ROOT/data/qc_published_genomes/quality_published_genomes.tsv" \
    --quality_library "$DB_ROOT/compleasm" --quality_lineage stramenopiles --qc_tool compleasm

nextflow run "$PIPELINE" -profile singularity -w "$PROJECT_DATA/qc/work" \
    --fasta "$PROJECT_DATA/inputs/reference-genomes/*.fna.gz" \
    --output "$REPO_ROOT/data/qc_published_genomes/busco_published_genomes.tsv" \
    --quality_library "$DB_ROOT/busco_downloads" --quality_lineage stramenopiles_odb12 --qc_tool busco
