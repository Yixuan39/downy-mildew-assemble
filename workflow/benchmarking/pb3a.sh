#!/bin/bash
#SBATCH --job-name=benchmark_pb3a
#SBATCH --partition=compute_partners
#SBATCH --qos=p_brc
#SBATCH --constraint=turin&epyc9655
#SBATCH --cpus-per-task=64
#SBATCH --mem=512G
#SBATCH --tmp=500G
#SBATCH --time=08:00:00

set -euo pipefail
REPO_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)"
PROJECT_DATA="${PROJECT_DATA:-/share/callahanlabbio/$USER/downy}"
DB_ROOT="${DB_ROOT:-/share/callahanlabbio/$USER/db}"
LOCAL_SCRATCH="/scratch/${USER}_${SLURM_JOB_ID}_pb3a"
IMAGES="$PROJECT_DATA/images"
PIPELINE="$PROJECT_DATA/software/targetasm/main.nf"
export SINGULARITY_CACHEDIR="$PROJECT_DATA/.singularity_cache" SINGULARITY_TMPDIR="$LOCAL_SCRATCH/stmp" NXF_SINGULARITY_CACHEDIR="$IMAGES" SINGULARITY_BIND="/share/callahanlabbio,$LOCAL_SCRATCH"

READS="$PROJECT_DATA/inputs/pb3a/Pb3A.fastq.gz"
REF_FASTA="$PROJECT_DATA/inputs/pb3a/GCA_036867785.1.fna.gz"
PB3A_ROOT="$PROJECT_DATA/results/benchmarking/Pb3A"
HIFI_DIR="$PB3A_ROOT/hifiasm"
ARM_DIR="$PB3A_ROOT/targetasm_downsample"
EVAL_DIR="$LOCAL_SCRATCH/eval"
QC_DIR="$REPO_ROOT/data/benchmark_qc"
mkdir -p "$HIFI_DIR" "$ARM_DIR" "$LOCAL_SCRATCH/gx" "$EVAL_DIR/inputs" "$SINGULARITY_CACHEDIR" "$SINGULARITY_TMPDIR"
trap 'rm -rf "$LOCAL_SCRATCH"' EXIT

timed_step() {
    local timing_file="$1" step="$2" start=$(date +%s); shift 2
    "$@"
    printf "%s\t%s\n" "$step" "$(( $(date +%s) - start ))" >> "$timing_file"
}

printf "step\tseconds\n" > "$HIFI_DIR/timing.tsv"
timed_step "$HIFI_DIR/timing.tsv" "assembly" \
    singularity exec "$IMAGES/quay.io-biocontainers-hifiasm-0.25.0--h5ca1c30_0.img" \
    hifiasm -t "$SLURM_CPUS_PER_TASK" -l 2 --primary -o "$HIFI_DIR/Pb3A" "$READS"
timed_step "$HIFI_DIR/timing.tsv" "gfa_to_fasta" \
    bash -o pipefail -c 'singularity exec "$1" gfatools gfa2fa "$2" | gzip > "$3"' _ \
    "$IMAGES/quay.io-biocontainers-gfatools-0.5.5--h577a1d6_0.img" "$HIFI_DIR/Pb3A.p_ctg.gfa" "$HIFI_DIR/Pb3A.fasta.gz"
awk -F'\t' 'NR > 1 {t += $2} END {print "Total\t" t}' "$HIFI_DIR/timing.tsv" >> "$HIFI_DIR/timing.tsv"

cd "$ARM_DIR"
printf "sample,reads,genome_size,target_coverage\nPb3A,%s,25m,60\n" "$READS" > samplesheet.csv
printf "step\tseconds\n" > timing.tsv
timed_step timing.tsv "copy_gx_db" cp "$DB_ROOT/fcs-gx/all".* "$LOCAL_SCRATCH/gx/"
timed_step timing.tsv "targetasm" nextflow run "$PIPELINE" -profile singularity \
    --input samplesheet.csv --outdir "$ARM_DIR" --gx_db "$LOCAL_SCRATCH/gx" --tax_id 37360 \
    --hifiasm_option "-l 2" --threads "$SLURM_CPUS_PER_TASK" --fcs_gx_memory "500 GB" --rasusa_seed 2025
awk -F'\t' 'NR > 1 {t += $2} END {print "Total\t" t}' timing.tsv >> timing.tsv

ln -sfn "$HIFI_DIR/Pb3A.fasta.gz" "$EVAL_DIR/inputs/hifiasm.fasta.gz"
ln -sfn "$ARM_DIR/Pb3A.fasta.gz" "$EVAL_DIR/inputs/targetasm_downsample.fasta.gz"
ln -sfn "$REF_FASTA" "$EVAL_DIR/inputs/T2T_reference.fasta.gz"
gzip -dc "$REF_FASTA" > "$EVAL_DIR/T2T_ref.fasta"

cd "$EVAL_DIR"
nextflow run "$PIPELINE" -profile singularity --fasta "$EVAL_DIR/inputs/*.fasta.gz" \
    --output "$QC_DIR/pb3a_compleasm.tsv" --quality_library "$DB_ROOT/compleasm" --quality_lineage eukaryota --qc_tool compleasm
nextflow run "$PIPELINE" -profile singularity --fasta "$EVAL_DIR/inputs/*.fasta.gz" \
    --output "$QC_DIR/pb3a_busco.tsv" --quality_library "$DB_ROOT/busco_downloads" --quality_lineage eukaryota_odb12 --qc_tool busco

singularity exec "$IMAGES/quay.io-biocontainers-quast-5.3.0--py313pl5321h5ca1c30_2.img" \
    quast --output-dir "$EVAL_DIR/quast_ref" --threads "$SLURM_CPUS_PER_TASK" --eukaryote \
    -r "$EVAL_DIR/T2T_ref.fasta" -l "hifiasm,targetasm_downsample,T2T_reference" \
    "$EVAL_DIR/inputs/hifiasm.fasta.gz" "$EVAL_DIR/inputs/targetasm_downsample.fasta.gz" "$EVAL_DIR/inputs/T2T_reference.fasta.gz"
cp "$EVAL_DIR/quast_ref/transposed_report.tsv" "$QC_DIR/pb3a_quast_ref.tsv"

awk -F'\t' -v OFS='\t' 'BEGIN {print "method_id", "seconds"}
    $1 == "Total" {n = split(FILENAME, p, "/"); print p[n - 1], $2}' \
    "$HIFI_DIR/timing.tsv" "$ARM_DIR/timing.tsv" > "$QC_DIR/pb3a_runtime.tsv"
