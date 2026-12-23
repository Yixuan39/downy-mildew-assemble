#!/bin/bash
#SBATCH --job-name=rnaseq
#SBATCH --partition=compute_partners
#SBATCH --qos=p_brc
#SBATCH --cpus-per-task=2
#SBATCH --mem=8G
#SBATCH --time=3-00:00:00

set -euo pipefail
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DATA="${PROJECT_DATA:-/share/callahanlabbio/$USER/downy}"
DB_ROOT="${DB_ROOT:-/share/callahanlabbio/$USER/db}"
export SINGULARITY_CACHEDIR="$PROJECT_DATA/.singularity_cache" SINGULARITY_TMPDIR="$PROJECT_DATA/.singularity_tmp" NXF_SINGULARITY_CACHEDIR="$PROJECT_DATA/images"

case "$1" in
    MSU1) assembly=Pseudoperonospora_cubensis_MSU1; output=Pcub_MSU1 ;;
    SC1982) assembly=Pseudoperonospora_cubensis_SC1982; output=Pcub_SC1982 ;;
    OR502AA) assembly=Pseudoperonospora_humuli_OR502AA; output=Phum_OR502AA ;;
esac

mkdir -p "$PROJECT_DATA/results/rnaseq-support" "$SINGULARITY_CACHEDIR" "$SINGULARITY_TMPDIR"
samplesheet="$PROJECT_DATA/results/rnaseq-support/samplesheet_$1.csv"
sed "s|,inputs/|,$PROJECT_DATA/inputs/|g" "$SCRIPT_DIR/config/samplesheet_$1.csv" > "$samplesheet"

nextflow run nf-core/rnaseq -r 3.26.0 \
    -w "$PROJECT_DATA/results/rnaseq-support/${output}_work" \
    --input "$samplesheet" \
    --outdir "$PROJECT_DATA/results/rnaseq-support/$output" \
    --gff "$PROJECT_DATA/results/repeatmask-gene-prediction/focal/helixer/$assembly.gff" \
    --fasta "$PROJECT_DATA/results/assembly-qc/nuclear/$assembly.fasta.gz" \
    --contaminant_screening kraken2_bracken --kraken_db "$DB_ROOT/kraken2/PlusPFP" \
    --aligner star_salmon \
    --skip_biotype_qc true \
    --featurecounts_feature_type exon \
    --featurecounts_group_type gene_id \
    --min_mapped_reads 0 \
    -profile singularity \
    -c "$SCRIPT_DIR/config/custom.config"
