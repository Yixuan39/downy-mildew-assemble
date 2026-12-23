#!/bin/bash
#SBATCH --job-name=benchmark_hifiasm_blastn
#SBATCH --partition=compute_partners
#SBATCH --qos=p_brc
#SBATCH --constraint=turin&epyc9655
#SBATCH --cpus-per-task=64
#SBATCH --mem=512G
#SBATCH --tmp=500G
#SBATCH --time=10-00:00:00
#SBATCH --array=0-3

set -euo pipefail
REPO_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)"
PROJECT_DATA="${PROJECT_DATA:-/share/callahanlabbio/$USER/downy}"
DB_ROOT="${DB_ROOT:-/share/callahanlabbio/$USER/db}"
NT_DB="${NT_DB:-$DB_ROOT/blast/nt_July2023/nt}"
LOCAL_NT="/scratch/${USER}_${SLURM_JOB_ID}_${SLURM_ARRAY_TASK_ID}_nt"
IMAGES="$PROJECT_DATA/images"
export SINGULARITY_BIND="/share/callahanlabbio,$LOCAL_NT"

SAMPLES=(UA202013 MSU1 SC1982 OR502AA)
SAMPLE="${SAMPLES[$SLURM_ARRAY_TASK_ID]}"
HIFIASM_DIR="$PROJECT_DATA/results/benchmarking/$SAMPLE/hifiasm"
OUTDIR="$PROJECT_DATA/results/benchmarking/$SAMPLE/hifiasm_blastn"
TIMING="$OUTDIR/timing.tsv"

hifiasm_seconds="$(awk -F'\t' '$1 == "Total" {print $2}' "$HIFIASM_DIR/timing.tsv")"
mkdir -p "$OUTDIR" "$LOCAL_NT"
trap 'rm -rf "$LOCAL_NT" "$OUTDIR/${SAMPLE}_contigs.fasta"' EXIT
printf "step\tseconds\nhifiasm\t%s\n" "$hifiasm_seconds" > "$TIMING"

run_step() {
    local step="$1" start=$(date +%s); shift
    "$@"
    printf "%s\t%s\n" "$step" "$(( $(date +%s) - start ))" >> "$TIMING"
}

run_step "copy_nt_db" cp -a "$(dirname "$NT_DB")/." "$LOCAL_NT/"
run_step "decompress" bash -o pipefail -c 'gzip -dc "$1" > "$2"' _ "$HIFIASM_DIR/$SAMPLE.fasta.gz" "$OUTDIR/${SAMPLE}_contigs.fasta"

run_step "blastn_contigs" \
    singularity exec "$IMAGES/quay.io-biocontainers-blast-2.14.1--pl5321h6f7f691_0.img" \
    blastn -query "$OUTDIR/${SAMPLE}_contigs.fasta" -db "$LOCAL_NT/$(basename "$NT_DB")" \
        -outfmt "6 qseqid sseqid pident length qlen slen evalue staxids" \
        -max_target_seqs 1 -max_hsps 1 -evalue 1e-10 -perc_identity 95 \
        -num_threads "$SLURM_CPUS_PER_TASK" -out "$OUTDIR/contigs_blast.tsv"

run_step "filter_oomycete_contigs" \
    awk -F'\t' 'NR == FNR {wanted[$1] = 1; next} {
        n = split($8, taxids, /;/)
        for (i = 1; i <= n; i++) if (taxids[i] in wanted) { print $1; next }
    }' "$REPO_ROOT/data/oomycete_taxids.txt" "$OUTDIR/contigs_blast.tsv" > "$OUTDIR/oomycete_contigs.txt"

run_step "write_filtered_fasta" \
    singularity exec "$IMAGES/quay.io-biocontainers-seqkit-2.10.0--h9ee0642_0.img" \
    seqkit grep -f "$OUTDIR/oomycete_contigs.txt" -o "$OUTDIR/$SAMPLE.fasta.gz" "$OUTDIR/${SAMPLE}_contigs.fasta"

awk -F'\t' 'NR > 1 {total += $2} END {print "Total\t" total}' "$TIMING" >> "$TIMING"
