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
READ_DIR="$PROJECT_DATA/results/read-filtering-screening/reads"
OUTDIR="$PROJECT_DATA/results/assembly"
export SINGULARITY_CACHEDIR="$PROJECT_DATA/.singularity_cache" SINGULARITY_TMPDIR="$PROJECT_DATA/.singularity_tmp" NXF_SINGULARITY_CACHEDIR="$PROJECT_DATA/images"
mkdir -p "$OUTDIR" "$SINGULARITY_CACHEDIR" "$SINGULARITY_TMPDIR"

cat <<EOF > "$OUTDIR/samplesheet.csv"
sample,reads,genome_size,target_coverage
Quesada_SQIIe_MSU1,$READ_DIR/focal/Quesada_SQIIe_MSU1.fastq.gz,90m,60
Quesada_SQIIe_SC1982,$READ_DIR/focal/Quesada_SQIIe_SC1982.fastq.gz,90m,60
Quesada_SQIIe_Phumuli,$READ_DIR/focal/Quesada_SQIIe_Phumuli.fastq.gz,80m,60
UA202013,$READ_DIR/UA202013/UA202013.fastq.gz,60m,0
EOF

unset SLURM_JOB_ID SLURM_MEM_PER_NODE SLURM_MEM_PER_CPU SLURM_CPUS_PER_TASK SLURM_NTASKS
nextflow run "$PROJECT_DATA/software/targetasm/main.nf" \
    -profile slurm,singularity \
    -w "$OUTDIR/work" \
    --input "$OUTDIR/samplesheet.csv" \
    --outdir "$OUTDIR" \
    --gx_db "$DB_ROOT/fcs-gx" \
    --tax_id 4762 \
    --rasusa_seed 2025 \
    --hifiasm_option '-l 2' \
    --threads 32 \
    --quality_library "$DB_ROOT/compleasm" \
    --quality_lineage stramenopiles \
    --keep_intermediates
