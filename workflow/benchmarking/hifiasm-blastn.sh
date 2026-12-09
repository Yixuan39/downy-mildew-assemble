#!/bin/bash
#SBATCH --job-name=benchmark_hifiasm_blastn
#SBATCH --partition=compute_partners
#SBATCH --qos=p_brc
#SBATCH --account=callahanlabbio_cpu
#SBATCH --constraint=turin&epyc9655
#SBATCH --cpus-per-task=64
#SBATCH --mem=500G
#SBATCH --tmp=500G
#SBATCH --time=10-00:00:00
#SBATCH --array=0-3
#SBATCH --output=benchmark_hifiasm_blastn_%A_%a.out
# Keeps the hifiasm assembly's contigs with an oomycete BLASTN hit in the July 2023 NCBI nt (BLAST+
# 2.14.1, staged to node-local /scratch just like FCS-GX). Runtime is the hifiasm Total plus the steps below.
set -euo pipefail
PROJECT_DATA="${PROJECT_DATA:-/share/callahanlabbio/yyang55/downy-benchmark}"
REPO_ROOT="${REPO_ROOT:-$PROJECT_DATA/downy-mildew-assemble}"
NT_DB="${NT_DB:-/rsstu/users/b/bcallah/MIRA2/yyang55/blastDB/nt_July2023/nt}"
LOCAL_NT="${LOCAL_NT:-/scratch/${USER}_${SLURM_JOB_ID:-0}_${SLURM_ARRAY_TASK_ID:-0}_nt}"
IMAGES="$PROJECT_DATA/images"
export SINGULARITY_BIND="/share/callahanlabbio,${LOCAL_NT}"
CONTAINER_BIN="${CONTAINER_BIN:-$(command -v singularity >/dev/null 2>&1 && echo singularity || echo apptainer)}"
THREADS="$SLURM_CPUS_PER_TASK"
SAMPLES=(UA202013 MSU1 SC1982 OR502AA)
SAMPLE="${SAMPLES[$SLURM_ARRAY_TASK_ID]}"
TAXIDS_FILE="${REPO_ROOT}/data/oomycete_taxids.txt"
HIFIASM_DIR="${PROJECT_DATA}/results/benchmarking/${SAMPLE}/hifiasm"
OUTDIR="${PROJECT_DATA}/results/benchmarking/${SAMPLE}/hifiasm_blastn"
TIMING="${OUTDIR}/timing.tsv"

hifiasm_seconds="$(awk -F'\t' '$1 == "Total" {print $2}' "${HIFIASM_DIR}/timing.tsv")"
[[ -n "${hifiasm_seconds}" ]] || { echo "hifiasm has not finished: ${HIFIASM_DIR}" >&2; exit 1; }
mkdir -p "${OUTDIR}"
printf "step\tseconds\nhifiasm\t%s\n" "${hifiasm_seconds}" > "${TIMING}"

run_step() {
    local step="$1" start
    shift
    echo "[$(date '+%F %T')] ${step}"
    start=$(date +%s)
    "$@"
    printf "%s\t%s\n" "${step}" "$(( $(date +%s) - start ))" >> "${TIMING}"
}

trap 'rm -rf "${LOCAL_NT}" "${OUTDIR}/${SAMPLE}_contigs.fasta"' EXIT
run_step "copy_nt_db" bash -c 'mkdir -p "$2" && cp -a "$1/." "$2/"' _ "$(dirname "${NT_DB}")" "${LOCAL_NT}"

run_step "decompress" \
    bash -o pipefail -c 'gzip -dc "$1" > "$2"' _ \
        "${HIFIASM_DIR}/${SAMPLE}.fasta.gz" \
        "${OUTDIR}/${SAMPLE}_contigs.fasta"

run_step "blastn_contigs" \
    "${CONTAINER_BIN}" exec "${IMAGES}/quay.io-biocontainers-blast-2.14.1--pl5321h6f7f691_0.img" \
    blastn \
        -query "${OUTDIR}/${SAMPLE}_contigs.fasta" \
        -db "${LOCAL_NT}/$(basename "${NT_DB}")" \
        -outfmt "6 qseqid sseqid pident length qlen slen evalue staxids" \
        -max_target_seqs 1 \
        -max_hsps 1 \
        -evalue 1e-10 \
        -perc_identity 95 \
        -num_threads "${THREADS}" \
        -out "${OUTDIR}/contigs_blast.tsv"

run_step "filter_oomycete_contigs" \
    bash -o pipefail -c '
        awk -F"\t" '\''
            NR == FNR {
                wanted[$1] = 1
                next
            }
            {
                n = split($8, taxids, /;/)
                for (i = 1; i <= n; i++) {
                    gsub(/^[[:space:]]+|[[:space:]]+$/, "", taxids[i])
                    if (taxids[i] in wanted) {
                        print $1
                        next
                    }
                }
            }
        '\'' "$1" "$2" > "$3"
    ' \
        _ \
        "${TAXIDS_FILE}" \
        "${OUTDIR}/contigs_blast.tsv" \
        "${OUTDIR}/oomycete_contigs.txt"

echo "Oomycete contigs: $(wc -l < "${OUTDIR}/oomycete_contigs.txt")"

run_step "write_filtered_fasta" \
    bash -o pipefail -c 'awk '\''NR == FNR {keep[$1]; next} /^>/ {p = (substr($1, 2) in keep)} p'\'' "$1" "$2" | gzip > "$3"' _ \
        "${OUTDIR}/oomycete_contigs.txt" \
        "${OUTDIR}/${SAMPLE}_contigs.fasta" \
        "${OUTDIR}/${SAMPLE}.fasta.gz"

awk -F'\t' 'NR > 1 {total += $2} END {print "Total\t" total}' "${TIMING}" >> "${TIMING}"
echo "Done: ${OUTDIR}/${SAMPLE}.fasta.gz"
