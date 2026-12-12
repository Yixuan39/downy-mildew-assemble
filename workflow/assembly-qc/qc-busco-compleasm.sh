#!/bin/bash
#SBATCH --job-name=qc_busco_compleasm
#SBATCH --partition=compute_partners
#SBATCH --qos=p_brc
#SBATCH --account=callahanlabbio_cpu
#SBATCH --cpus-per-task=32
#SBATCH --mem=64G
#SBATCH --time=06:00:00
#SBATCH --output=qc_busco_compleasm_%j.out
# Evaluates finalized nuclear genomes (plus published P. effusa UA202013) in genome mode and Helixer
# predicted proteomes in protein mode with both official BUSCO 5.8.2 and Compleasm 0.2.10
# against stramenopiles_odb12 (n = 697), writing data/qc_final_assemblies/busco_compleasm_summary.tsv.
set -euo pipefail

PROJECT_DATA="${PROJECT_DATA:-/share/callahanlabbio/yyang55/downy-benchmark}"
REPO_ROOT="${REPO_ROOT:-$PROJECT_DATA/downy-mildew-assemble}"
NUCLEAR_DIR="${NUCLEAR_DIR:-$PROJECT_DATA/results/assembly-qc/nuclear}"
UA_REF="${UA_REF:-$PROJECT_DATA/inputs/reference-genomes/Peronospora_effusa_UA202013.fna.gz}"
[[ -s "$UA_REF" ]] || UA_REF="$PROJECT_DATA/gb_revision/focal_inputs/nuclear/Peronospora_effusa_UA202013.fasta.gz"
PROTEOME_DIR="${PROTEOME_DIR:-$PROJECT_DATA/results/repeatmask-gene-prediction/focal/proteins}"
COMPLEASM_DB="${COMPLEASM_DB:-/share/callahanlabbio/yyang55/downy-review-20261114/db/compleasm}"
BUSCO_DB="${BUSCO_DB:-$PROJECT_DATA/gb_revision/busco_downloads}"
IMAGES="${IMAGES:-$PROJECT_DATA/images}"

CONTAINER_BIN="${CONTAINER_BIN:-$(command -v singularity >/dev/null 2>&1 && echo singularity || echo apptainer)}"
THREADS="${SLURM_CPUS_PER_TASK:-32}"
WORK_ROOT="${PROJECT_DATA}/qc/busco_compleasm_work_${SLURM_JOB_ID:-local}"
export SINGULARITY_CACHEDIR="$PROJECT_DATA/.singularity_cache"
export SINGULARITY_TMPDIR="${WORK_ROOT}/stmp"
export SINGULARITY_BIND="/share/callahanlabbio"
mkdir -p "$WORK_ROOT" "$SINGULARITY_TMPDIR"
trap 'rm -rf "${WORK_ROOT}"' EXIT

cp -a "$COMPLEASM_DB" "${WORK_ROOT}/compleasm_db"
COMP_IMG="${IMAGES}/quay.io-biocontainers-compleasm-0.2.10--pyhdfd78af_0.img"
BUSCO_IMG="${IMAGES}/quay.io-biocontainers-busco-5.8.2--pyhdfd78af_0.img"

GENOMES=(
    Peronospora_effusa_UA202013
    Peronospora_effusa_UA202013_star
    Pseudoperonospora_cubensis_MSU1
    Pseudoperonospora_cubensis_SC1982
    Pseudoperonospora_humuli_OR502AA
)
PROTEOMES=(
    Peronospora_effusa_UA202013_star
    Pseudoperonospora_cubensis_MSU1
    Pseudoperonospora_cubensis_SC1982
    Pseudoperonospora_humuli_OR502AA
)

for sample in "${GENOMES[@]}"; do
    sdir="${WORK_ROOT}/genome_${sample}"
    mkdir -p "$sdir"
    if [[ "$sample" == "Peronospora_effusa_UA202013" ]]; then
        src="$UA_REF"
    else
        src="${NUCLEAR_DIR}/${sample}.fasta.gz"
    fi
    gzip -dc "$src" > "${sdir}/input.fasta"

    "$CONTAINER_BIN" exec "$BUSCO_IMG" busco \
        -i "${sdir}/input.fasta" -m genome -l stramenopiles_odb12 --offline \
        --download_path "$BUSCO_DB" -c "$THREADS" -f --out_path "$sdir" -o busco

    "$CONTAINER_BIN" exec "$COMP_IMG" compleasm run \
        --assembly_path "${sdir}/input.fasta" --output_dir "${sdir}/compleasm" \
        --threads "$THREADS" --library_path "${WORK_ROOT}/compleasm_db" --lineage stramenopiles
    rm -f "${sdir}/input.fasta"
done

for sample in "${PROTEOMES[@]}"; do
    sdir="${WORK_ROOT}/protein_${sample}"
    mkdir -p "$sdir"
    src="${PROTEOME_DIR}/${sample}.faa"
    [[ -s "$src" ]] || { echo "Missing proteome FASTA: $src" >&2; exit 1; }

    "$CONTAINER_BIN" exec "$BUSCO_IMG" busco \
        -i "$src" -m proteins -l stramenopiles_odb12 --offline \
        --download_path "$BUSCO_DB" -c "$THREADS" -f --out_path "$sdir" -o busco

    "$CONTAINER_BIN" exec "$COMP_IMG" compleasm protein \
        -p "$src" -o "${sdir}/compleasm" \
        -t "$THREADS" -L "${WORK_ROOT}/compleasm_db" -l stramenopiles
done

OUT_TSV="${REPO_ROOT}/data/qc_final_assemblies/busco_compleasm_summary.tsv"
python3 - "$WORK_ROOT" "$OUT_TSV" <<'PY'
import glob, pathlib, re, sys

work = pathlib.Path(sys.argv[1])
out_tsv = pathlib.Path(sys.argv[2])

genomes = [
    "Peronospora_effusa_UA202013",
    "Peronospora_effusa_UA202013_star",
    "Pseudoperonospora_cubensis_MSU1",
    "Pseudoperonospora_cubensis_SC1982",
    "Pseudoperonospora_humuli_OR502AA",
]
proteomes = genomes[1:]

rows = ["tool\tmode\tsample\tcomplete_pct\tsingle_pct\tduplicated_pct\tfragmented_pct\tmissing_pct\tn_markers"]

def parse_busco(bdir: pathlib.Path):
    sf = glob.glob(str(bdir / "short_summary*.txt"))[0]
    m = re.search(
        r"C:\s*([0-9.]+)%\[S:\s*([0-9.]+)%,\s*D:\s*([0-9.]+)%\],\s*F:\s*([0-9.]+)%,\s*M:\s*([0-9.]+)%,\s*n:\s*([0-9]+)",
        pathlib.Path(sf).read_text(),
    )
    return m.groups()

def parse_comp(cfile: pathlib.Path):
    vals = {}
    for line in cfile.read_text().splitlines():
        m = re.fullmatch(r"\s*([SDFIMN]):\s*([^,%]+)%?.*", line)
        if m:
            vals[m.group(1)] = m.group(2).strip()
    s = float(vals["S"])
    d = float(vals["D"])
    f = float(vals["F"]) + float(vals.get("I", "0"))
    mis = float(vals["M"])
    c = round(s + d, 2)
    return (str(c), str(round(s, 2)), str(round(d, 2)), str(round(f, 2)), str(round(mis, 2)), vals["N"])

for sample in genomes:
    c, s, d, f, m, n = parse_busco(work / f"genome_{sample}" / "busco")
    rows.append(f"BUSCO_5.8.2\tgenome\t{sample}\t{c}\t{s}\t{d}\t{f}\t{m}\t{n}")
for sample in proteomes:
    c, s, d, f, m, n = parse_busco(work / f"protein_{sample}" / "busco")
    rows.append(f"BUSCO_5.8.2\tprotein\t{sample}\t{c}\t{s}\t{d}\t{f}\t{m}\t{n}")
for sample in genomes:
    c, s, d, f, m, n = parse_comp(work / f"genome_{sample}" / "compleasm" / "summary.txt")
    rows.append(f"compleasm_0.2.10\tgenome\t{sample}\t{c}\t{s}\t{d}\t{f}\t{m}\t{n}")
for sample in proteomes:
    c, s, d, f, m, n = parse_comp(work / f"protein_{sample}" / "compleasm" / "summary.txt")
    rows.append(f"compleasm_0.2.10\tprotein\t{sample}\t{c}\t{s}\t{d}\t{f}\t{m}\t{n}")

out_tsv.write_text("\n".join(rows) + "\n")
print(f"Wrote {out_tsv} ({len(rows)-1} rows)")
PY
