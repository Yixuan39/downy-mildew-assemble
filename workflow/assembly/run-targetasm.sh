#!/bin/bash
#SBATCH --job-name=targetasm
#SBATCH --partition=compute_partners
#SBATCH --qos=p_brc
#SBATCH --cpus-per-task=2
#SBATCH --mem=8G
#SBATCH --time=2-00:00:00

set -euo pipefail
PROJECT_DATA="${PROJECT_DATA:-/share/callahanlabbio/$USER/downy}"
DB_ROOT="${DB_ROOT:-/share/callahanlabbio/$USER/db}"
export SINGULARITY_CACHEDIR="$PROJECT_DATA/.singularity_cache" SINGULARITY_TMPDIR="$PROJECT_DATA/.singularity_tmp" NXF_SINGULARITY_CACHEDIR="$PROJECT_DATA/images"

case "$1" in
    MSU1) run=Quesada_SQIIe_MSU1; reads="$PROJECT_DATA/results/read-filtering-screening/reads/focal/$run.fastq.gz"; size=90m; cov=60 ;;
    SC1982) run=Quesada_SQIIe_SC1982; reads="$PROJECT_DATA/results/read-filtering-screening/reads/focal/$run.fastq.gz"; size=90m; cov=60 ;;
    OR502AA) run=Quesada_SQIIe_Phumuli; reads="$PROJECT_DATA/results/read-filtering-screening/reads/focal/$run.fastq.gz"; size=80m; cov=60 ;;
    UA202013) run=UA202013; reads="$PROJECT_DATA/results/read-filtering-screening/reads/UA202013/UA202013.fastq.gz"; size=60m; cov=0 ;;
esac

outdir="$PROJECT_DATA/results/assembly/$run"
mkdir -p "$outdir" "$SINGULARITY_CACHEDIR" "$SINGULARITY_TMPDIR"
printf 'sample,reads,genome_size,target_coverage\n%s,%s,%s,%s\n' "$run" "$reads" "$size" "$cov" > "$outdir/samplesheet.csv"

nextflow run "$PROJECT_DATA/software/targetasm/main.nf" \
    -profile slurm,singularity \
    -w "$outdir/work" \
    --input "$outdir/samplesheet.csv" \
    --outdir "$outdir" \
    --gx_db "$DB_ROOT/fcs-gx/all" \
    --tax_id 4762 \
    --rasusa_seed 2025 \
    --hifiasm_option '-l 2' \
    --threads 32 \
    --quality_library "$DB_ROOT/compleasm" \
    --quality_lineage stramenopiles \
    --keep_intermediates
