#!/bin/bash
#SBATCH --job-name=benchmark_pb3a
#SBATCH --partition=compute_partners
#SBATCH --qos=p_brc
#SBATCH --account=callahanlabbio_cpu
#SBATCH --constraint=turin&epyc9655
#SBATCH --cpus-per-task=64
#SBATCH --mem=512G
#SBATCH --tmp=500G
#SBATCH --time=08:00:00
#SBATCH --output=benchmark_pb3a_%j.out
# Cross-phylum obligate biotroph benchmark on Plasmodiophora brassicae Pb3A (Rhizaria, SRR28122731)
# against its 20-chromosome T2T reference (GCA_036867785.1), writing data/benchmark_qc/pb3a_benchmark_summary.tsv.
set -euo pipefail

PROJECT_DATA="${PROJECT_DATA:-/share/callahanlabbio/yyang55/downy-benchmark}"
REPO_ROOT="${REPO_ROOT:-$PROJECT_DATA/downy-mildew-assemble}"
GX_DB="${GX_DB:-/share/callahanlabbio/yyang55/downy-review-20261114/db/fcs-gx/all}"
NT_DB="${NT_DB:-/rsstu/users/b/bcallah/MIRA2/yyang55/blastDB/nt_July2023/nt}"
COMPLEASM_DB="${COMPLEASM_DB:-/share/callahanlabbio/yyang55/downy-review-20261114/db/compleasm}"
BUSCO_DB="${BUSCO_DB:-$PROJECT_DATA/gb_revision/busco_downloads}"
NXF_ENV="${NXF_ENV:-/share/callahanlabbio/yyang55/envs/nextflow25}"

export PATH="$NXF_ENV/bin:$PATH" JAVA_HOME="$NXF_ENV/lib/jvm" NXF_OFFLINE=true
IMAGES="$PROJECT_DATA/images"
LOCAL_SCRATCH="/scratch/${USER}_${SLURM_JOB_ID:-0}_pb3a"
export NXF_HOME="${LOCAL_SCRATCH}/nxf_home"
LOCAL_GX="${LOCAL_SCRATCH}/gx"
LOCAL_NT="${LOCAL_SCRATCH}/nt"
export NXF_SINGULARITY_CACHEDIR="$IMAGES"
export SINGULARITY_CACHEDIR="$PROJECT_DATA/.singularity_cache"
export SINGULARITY_TMPDIR="${LOCAL_SCRATCH}/stmp"
export SINGULARITY_BIND="/share/callahanlabbio,/rsstu,${LOCAL_SCRATCH}"
CONTAINER_BIN="${CONTAINER_BIN:-$(command -v singularity >/dev/null 2>&1 && echo singularity || echo apptainer)}"
THREADS="${SLURM_CPUS_PER_TASK:-64}"
export GX_NUM_CORES="$THREADS"
PIPELINE="${TARGET_ASM_MAIN:-$PROJECT_DATA/software/targetasm/main.nf}"

PB3A_IN="$PROJECT_DATA/inputs/pb3a"
if [[ -s "$PB3A_IN/Pb3A.fastq.gz" ]]; then
    DEFAULT_PB_READS="$PB3A_IN/Pb3A.fastq.gz"
else
    DEFAULT_PB_READS="$PB3A_IN/SRR28122731.fastq.gz"
fi
if [[ -s "$PB3A_IN/Pb3A_T2T.fna" ]]; then
    DEFAULT_PB_REF="$PB3A_IN/Pb3A_T2T.fna"
else
    DEFAULT_PB_REF="$PB3A_IN/GCA_036867785.1.fna.gz"
fi
READS="${PB3A_READS:-$DEFAULT_PB_READS}"
REF_FASTA="${PB3A_REF:-$DEFAULT_PB_REF}"
[[ -s "$READS" ]] || { echo "Missing Pb3A HiFi reads: $READS" >&2; exit 1; }
[[ -s "$REF_FASTA" ]] || { echo "Missing Pb3A T2T reference: $REF_FASTA" >&2; exit 1; }

PB3A_ROOT="${PROJECT_DATA}/results/benchmarking/Pb3A"
mkdir -p "$PB3A_ROOT" "$LOCAL_GX" "$SINGULARITY_TMPDIR"
trap 'rm -rf "${LOCAL_SCRATCH}"' EXIT

timed_step() {
    local timing_file="$1" step="$2" start
    shift 2
    echo "[$(date '+%F %T')] Pb3A :: ${step}"
    start=$(date +%s)
    "$@"
    printf "%s\t%s\n" "${step}" "$(( $(date +%s) - start ))" >> "${timing_file}"
}

# Stage FCS-GX database once to node-local NVMe scratch and record its copy duration
GX_COPY_START=$(date +%s)
cp "${GX_DB}".* "${LOCAL_GX}/"
GX_COPY_SEC=$(( $(date +%s) - GX_COPY_START ))

# 1. hifiasm baseline (reuse if already completed)
HIFI_DIR="${PB3A_ROOT}/hifiasm"
if [[ ! -s "${HIFI_DIR}/Pb3A.fasta.gz" || ! -s "${HIFI_DIR}/timing.tsv" ]]; then
    mkdir -p "$HIFI_DIR"
    printf "step\tseconds\n" > "${HIFI_DIR}/timing.tsv"
    timed_step "${HIFI_DIR}/timing.tsv" "assembly" \
        "$CONTAINER_BIN" exec "${IMAGES}/quay.io-biocontainers-hifiasm-0.25.0--h5ca1c30_0.img" \
        hifiasm -t "$THREADS" -l 2 --primary -o "${HIFI_DIR}/Pb3A" "$READS"
    timed_step "${HIFI_DIR}/timing.tsv" "gfa_to_fasta" \
        bash -o pipefail -c '"$4" exec "$1" gfatools gfa2fa "$2" | gzip > "$3"' _ \
        "${IMAGES}/quay.io-biocontainers-gfatools-0.5.5--h577a1d6_0.img" \
        "${HIFI_DIR}/Pb3A.p_ctg.gfa" "${HIFI_DIR}/Pb3A.fasta.gz" "$CONTAINER_BIN"
    awk -F'\t' 'NR > 1 {t += $2} END {print "Total\t" t}' "${HIFI_DIR}/timing.tsv" >> "${HIFI_DIR}/timing.tsv"
fi
HIFI_TOTAL="$(awk -F'\t' '$1 == "Total" {print $2}' "${HIFI_DIR}/timing.tsv")"

# 2. hifiasm + FCS-GX (taxid 37360; reuse if completed)
HFCS_DIR="${PB3A_ROOT}/hifiasm_fcsgx"
if [[ ! -s "${HFCS_DIR}/Pb3A.fasta.gz" || ! -s "${HFCS_DIR}/timing.tsv" ]]; then
    mkdir -p "$HFCS_DIR"
    printf "step\tseconds\nhifiasm\t%s\ncopy_gx_db\t%s\n" "$HIFI_TOTAL" "$GX_COPY_SEC" > "${HFCS_DIR}/timing.tsv"
    timed_step "${HFCS_DIR}/timing.tsv" "screen" \
        "$CONTAINER_BIN" exec "${IMAGES}/quay.io-biocontainers-ncbi-fcs-gx-0.5.5--h9948957_0.img" \
        run_gx.py --fasta "${HIFI_DIR}/Pb3A.fasta.gz" --tax-id 37360 --gx-db "$LOCAL_GX" --out-dir "$HFCS_DIR" --out-basename Pb3A
    timed_step "${HFCS_DIR}/timing.tsv" "clean" \
        bash -o pipefail -c '
            gzip -dc "$2" > "$3/input.fasta"
            "$4" exec "$1" gx clean-genome --input "$3/input.fasta" --action-report "$3/Pb3A.fcs_gx_report.txt" --output "$3/output.fasta"
            gzip -c "$3/output.fasta" > "$3/Pb3A.fasta.gz"
            rm -f "$3/input.fasta" "$3/output.fasta"
        ' _ "${IMAGES}/quay.io-biocontainers-ncbi-fcs-gx-0.5.5--h9948957_0.img" "${HIFI_DIR}/Pb3A.fasta.gz" "$HFCS_DIR" "$CONTAINER_BIN"
    awk -F'\t' 'NR > 1 {t += $2} END {print "Total\t" t}' "${HFCS_DIR}/timing.tsv" >> "${HFCS_DIR}/timing.tsv"
fi

# 3. hifiasm + BLASTN (reuse if completed; only copies nt if needed)
HBL_DIR="${PB3A_ROOT}/hifiasm_blastn"
if [[ ! -s "${HBL_DIR}/Pb3A.fasta.gz" || ! -s "${HBL_DIR}/timing.tsv" ]]; then
    mkdir -p "$HBL_DIR" "$LOCAL_NT"
    printf "step\tseconds\nhifiasm\t%s\n" "$HIFI_TOTAL" > "${HBL_DIR}/timing.tsv"
    timed_step "${HBL_DIR}/timing.tsv" "copy_nt_db" cp -a "$(dirname "$NT_DB")/." "$LOCAL_NT/"
    gzip -dc "${HIFI_DIR}/Pb3A.fasta.gz" > "${HBL_DIR}/contigs.fasta"
    timed_step "${HBL_DIR}/timing.tsv" "blastn" \
        "$CONTAINER_BIN" exec "${IMAGES}/quay.io-biocontainers-blast-2.14.1--pl5321h6f7f691_0.img" \
        blastn -query "${HBL_DIR}/contigs.fasta" -db "${LOCAL_NT}/$(basename "$NT_DB")" \
        -taxids 37360 -outfmt "6 qseqid sseqid pident length qlen slen evalue staxids" \
        -max_target_seqs 1 -max_hsps 1 -evalue 1e-10 -perc_identity 95 -num_threads "$THREADS" \
        -out "${HBL_DIR}/blast.tsv"
    cut -f1 "${HBL_DIR}/blast.tsv" | sort -u > "${HBL_DIR}/keep.txt"
    awk 'NR == FNR {keep[$1]; next} /^>/ {p = (substr($1, 2) in keep)} p' "${HBL_DIR}/keep.txt" "${HBL_DIR}/contigs.fasta" | gzip > "${HBL_DIR}/Pb3A.fasta.gz"
    rm -f "${HBL_DIR}/contigs.fasta" "${LOCAL_NT}"/*
    awk -F'\t' 'NR > 1 {t += $2} END {print "Total\t" t}' "${HBL_DIR}/timing.tsv" >> "${HBL_DIR}/timing.tsv"
fi

# 4. metaMDBG + FCS-GX (reuse if completed)
MFCS_DIR="${PB3A_ROOT}/metamdbg_fcsgx"
if [[ ! -s "${MFCS_DIR}/Pb3A.fasta.gz" || ! -s "${MFCS_DIR}/timing.tsv" ]]; then
    mkdir -p "$MFCS_DIR"
    printf "step\tseconds\n" > "${MFCS_DIR}/timing.tsv"
    timed_step "${MFCS_DIR}/timing.tsv" "assembly" \
        "$CONTAINER_BIN" exec "${IMAGES}/quay.io-biocontainers-metamdbg-1.2--h077b44d_0.img" \
        metaMDBG asm --out-dir "${MFCS_DIR}/metaMDBG" --in-hifi "$READS" --threads "$THREADS"
    printf "copy_gx_db\t%s\n" "$GX_COPY_SEC" >> "${MFCS_DIR}/timing.tsv"
    timed_step "${MFCS_DIR}/timing.tsv" "screen" \
        "$CONTAINER_BIN" exec "${IMAGES}/quay.io-biocontainers-ncbi-fcs-gx-0.5.5--h9948957_0.img" \
        run_gx.py --fasta "${MFCS_DIR}/metaMDBG/contigs.fasta.gz" --tax-id 37360 --gx-db "$LOCAL_GX" --out-dir "$MFCS_DIR" --out-basename Pb3A
    timed_step "${MFCS_DIR}/timing.tsv" "clean" \
        bash -o pipefail -c '
            gzip -dc "$2" > "$3/input.fasta"
            "$4" exec "$1" gx clean-genome --input "$3/input.fasta" --action-report "$3/Pb3A.fcs_gx_report.txt" --output "$3/output.fasta"
            gzip -c "$3/output.fasta" > "$3/Pb3A.fasta.gz"
            rm -f "$3/input.fasta" "$3/output.fasta"
        ' _ "${IMAGES}/quay.io-biocontainers-ncbi-fcs-gx-0.5.5--h9948957_0.img" "${MFCS_DIR}/metaMDBG/contigs.fasta.gz" "$MFCS_DIR" "$CONTAINER_BIN"
    awk -F'\t' 'NR > 1 {t += $2} END {print "Total\t" t}' "${MFCS_DIR}/timing.tsv" >> "${MFCS_DIR}/timing.tsv"
fi

# 5 & 6. Re-run targetasm 0.1.0 (without and with ~60x downsampling using genome_size=25m) cleanly
for arm in targetasm_no_downsample targetasm_downsample; do
    ARM_DIR="${PB3A_ROOT}/${arm}"
    COV="0"
    [[ "$arm" == "targetasm_downsample" ]] && COV="60"
    rm -rf "${ARM_DIR}/work" "${ARM_DIR}/.nextflow"* "${ARM_DIR}/fcs_gx" "${ARM_DIR}/pipeline_info" "${ARM_DIR}/Pb3A.fasta.gz"
    mkdir -p "$ARM_DIR"
    cd "$ARM_DIR"
    printf "sample,reads,genome_size,target_coverage\nPb3A,%s,25m,%s\n" "$READS" "$COV" > "${ARM_DIR}/samplesheet.csv"
    printf "step\tseconds\ncopy_gx_db\t%s\n" "$GX_COPY_SEC" > "${ARM_DIR}/timing.tsv"
    timed_step "${ARM_DIR}/timing.tsv" "targetasm" \
        nextflow run "$PIPELINE" \
        -profile singularity \
        --input "${ARM_DIR}/samplesheet.csv" \
        --outdir "$ARM_DIR" \
        --gx_db "$LOCAL_GX" \
        --tax_id 37360 \
        --hifiasm_option "-l 2" \
        --threads "$THREADS" \
        --fcs_gx_memory "500 GB" \
        --rasusa_seed 2025
    [[ -s "${ARM_DIR}/Pb3A.fasta.gz" ]] || { echo "Missing ${ARM_DIR}/Pb3A.fasta.gz" >&2; exit 1; }
    awk -F'\t' 'NR > 1 {t += $2} END {print "Total\t" t}' "${ARM_DIR}/timing.tsv" >> "${ARM_DIR}/timing.tsv"
done

# 7. Evaluate all 6 arms + T2T_reference with Compleasm 0.2.10, BUSCO 5.8.2, and QUAST 5.3.0 (-r T2T)
EVAL_DIR="${LOCAL_SCRATCH}/eval"
mkdir -p "$EVAL_DIR"
cp -a "$COMPLEASM_DB" "${EVAL_DIR}/compleasm_db"
if [[ "$REF_FASTA" == *.gz ]]; then
    gzip -dc "$REF_FASTA" > "${EVAL_DIR}/T2T_ref.fasta"
else
    cp "$REF_FASTA" "${EVAL_DIR}/T2T_ref.fasta"
fi

OUT_TSV="${REPO_ROOT}/data/benchmark_qc/pb3a_benchmark_summary.tsv"
printf "isolate\tmethod_id\tseconds\truntime_hours\tS\tD\tF\tM\tN\tbusco_C\tbusco_S\tbusco_D\tbusco_F\tbusco_M\tcontigs\ttotal_length\tlargest_contig\tgc_pct\tn50\tref_genome_fraction_pct\tref_duplication_ratio\tref_misassemblies\n" > "$OUT_TSV"

for method in hifiasm hifiasm_blastn hifiasm_fcsgx metamdbg_fcsgx targetasm_no_downsample targetasm_downsample T2T_reference; do
    WORK_M="${EVAL_DIR}/${method}"
    mkdir -p "$WORK_M"
    if [[ "$method" == "T2T_reference" ]]; then
        cp "${EVAL_DIR}/T2T_ref.fasta" "${WORK_M}/asm.fasta"
        SEC=0
    else
        gzip -dc "${PB3A_ROOT}/${method}/Pb3A.fasta.gz" > "${WORK_M}/asm.fasta"
        SEC="$(awk -F'\t' '$1 == "Total" {print $2}' "${PB3A_ROOT}/${method}/timing.tsv")"
    fi

    "$CONTAINER_BIN" exec "${IMAGES}/quay.io-biocontainers-compleasm-0.2.10--pyhdfd78af_0.img" \
        compleasm run --assembly_path "${WORK_M}/asm.fasta" --output_dir "${WORK_M}/compleasm" \
        --threads "$THREADS" --library_path "${EVAL_DIR}/compleasm_db" --lineage eukaryota

    "$CONTAINER_BIN" exec "${IMAGES}/quay.io-biocontainers-busco-5.8.2--pyhdfd78af_0.img" \
        busco -i "${WORK_M}/asm.fasta" -m genome -l eukaryota_odb12 --offline \
        --download_path "$BUSCO_DB" -c "$THREADS" -f --out_path "$WORK_M" -o busco

    "$CONTAINER_BIN" exec "${IMAGES}/quay.io-biocontainers-quast-5.3.0--py313pl5321h5ca1c30_2.img" \
        quast --output-dir "${WORK_M}/quast" --threads "$THREADS" --eukaryote \
        -r "${EVAL_DIR}/T2T_ref.fasta" "${WORK_M}/asm.fasta"

    python3 - "$method" "$SEC" "${WORK_M}/compleasm/summary.txt" "${WORK_M}/busco" "${WORK_M}/quast/report.tsv" >> "$OUT_TSV" <<'PY'
import csv, glob, pathlib, re, sys

method, sec_s, comp_path, busco_dir, quast_path = sys.argv[1:]
sec = int(sec_s)
hrs = f"{sec / 3600:.3f}" if sec else "0.0"

comp = {}
for line in pathlib.Path(comp_path).read_text().splitlines():
    m = re.fullmatch(r"\s*([SDFIMN]):\s*([^,%]+)%?.*", line)
    if m:
        comp[m.group(1)] = m.group(2).strip()

bs_files = glob.glob(f"{busco_dir}/short_summary*.txt")
bm = re.search(
    r"C:\s*([0-9.]+)%\[S:\s*([0-9.]+)%,\s*D:\s*([0-9.]+)%\],\s*F:\s*([0-9.]+)%,\s*M:\s*([0-9.]+)%",
    pathlib.Path(bs_files[0]).read_text(),
)
bc, bs, bd, bf, bmis = bm.groups()

q = {}
with open(quast_path) as fh:
    for row in csv.reader(fh, delimiter="\t"):
        if len(row) == 2:
            q[row[0]] = row[1]

print("\t".join([
    "Pb3A", method, str(sec), hrs,
    str(float(comp["S"])), str(float(comp["D"])), str(float(comp["F"])), str(float(comp["M"])), comp["N"],
    bc, bs, bd, bf, bmis,
    q.get("# contigs (>= 0 bp)", q["# contigs"]), q.get("Total length (>= 0 bp)", q["Total length"]), q["Largest contig"], q["GC (%)"], q["N50"],
    f"{float(q.get('Genome fraction (%)', 100.0)):.3f}",
    f"{float(q.get('Duplication ratio', 1.0)):.3f}",
    q.get("# misassemblies", "0"),
]))
PY
done
echo "Wrote ${OUT_TSV}"
