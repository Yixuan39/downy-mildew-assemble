#!/usr/bin/env bash

set -euo pipefail

PROJECT_DATA="${PROJECT_DATA:-$HOME/project_data/downy}"
DB_ROOT="${DB_ROOT:-$HOME/db}"
SOFTWARE_ROOT="${SOFTWARE_ROOT:-$HOME/software}"
CONTAINER_RUNTIME="${CONTAINER_RUNTIME:-$(command -v singularity >/dev/null 2>&1 && echo singularity || echo apptainer)}"

case "${1:-}" in
    MSU1) run=Quesada_SQIIe_MSU1; genome_size=90m; target_coverage=60 ;;
    SC1982) run=Quesada_SQIIe_SC1982; genome_size=90m; target_coverage=60 ;;
    OR502AA) run=Quesada_SQIIe_Phumuli; genome_size=80m; target_coverage=60 ;;
    UA202013) run=UA202013; genome_size=60m; target_coverage=0 ;;
    *) echo "Usage: $0 MSU1|SC1982|OR502AA|UA202013" >&2; exit 2 ;;
esac

if [[ "$run" == UA202013 ]]; then
    reads="$PROJECT_DATA/results/read-filtering-screening/reads/UA202013/UA202013.fastq.gz"
else
    reads="$PROJECT_DATA/results/read-filtering-screening/reads/focal/$run.fastq.gz"
fi

outdir="$PROJECT_DATA/results/assembly/$run"
mkdir -p "$outdir"
samplesheet="$outdir/samplesheet.csv"
printf 'sample,reads,genome_size,target_coverage\n%s,%s,%s,%s\n' "$run" "$reads" "$genome_size" "$target_coverage" > "$samplesheet"

nextflow run "${TARGET_ASM_DIR:-$SOFTWARE_ROOT/targetasm}/main.nf" \
    -profile "${NEXTFLOW_PROFILE:-slurm,$CONTAINER_RUNTIME}" \
    --input "$samplesheet" \
    --outdir "$outdir" \
    --gx_db "$DB_ROOT/fcs-gx/all" \
    --tax_id 4762 \
    --rasusa_seed 2025 \
    --hifiasm_option '-l 2' \
    --threads 32 \
    --quality_library "$DB_ROOT/compleasm" \
    --quality_lineage stramenopiles \
    --keep_intermediates
