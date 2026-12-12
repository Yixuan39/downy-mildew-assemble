#!/usr/bin/env bash

set -euo pipefail
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd -- "$SCRIPT_DIR/../.." && pwd)"
export PROJECT_DATA="${PROJECT_DATA:-$HOME/project_data/downy}"

HERE="$SCRIPT_DIR"
GB="${1:-$REPO_ROOT/data/mt_linkage/14_mitochondrial_genomes.gb}"
[[ "$GB" = /* ]] || GB="$REPO_ROOT/$GB"
OUT="${2:-$PROJECT_DATA/results/assembly-qc/mt-linkage}"
[[ "$OUT" = /* ]] || OUT="$REPO_ROOT/$OUT"
mkdir -p "$OUT/split" "$OUT/blast"

# 1. split into per-record .gb/.fna, renamed + reordered (order = chain order in the plot)
python - "$GB" "$OUT/split" <<'PY'
import sys
from Bio import SeqIO

gb, outdir = sys.argv[1], sys.argv[2]

# LOCUS name -> (row, label). Row order follows the nuclear synteny figure's tip
# order; the four taxa with no nuclear counterpart (P. viticola, Peronosclerospora,
# and the two extra NCBI Pseudoperonospora references) sit beside their congeners.
PLAN = {
    "NC_027966":                             (1,  "Pythium_insidiosum_NC_027966"),
    "NC_063805":                             (2,  "Plasmopara_halstedii_NC_063805"),
    "NC_045922":                             (3,  "Plasmopara_viticola_NC_045922"),
    "NC_040179":                             (4,  "Bremia_lactucae_NC_040179"),
    "NC_070108":                             (5,  "Peronosclerospora_sorghi_NC_070108"),
    "Phum_-_annotated_by_Tim_2-16-26":       (6,  "Pseudoperonospora_humuli_OR502AA"),
    "NC_042478":                             (7,  "Pseudoperonospora_humuli_NC_042478"),
    "Pcub_clade1_-_annotated_by_Tim_2-16-26":(8,  "Pseudoperonospora_cubensis_SC1982"),
    "Pcub_clade2_annotated_by_Tim_2-16-26":  (9,  "Pseudoperonospora_cubensis_MSU1"),
    "NC_027859":                             (10, "Pseudoperonospora_cubensis_NC_027859"),
    "NC_063790":                             (11, "Peronospora_belbahrii_NC_063790"),
    "KT893455":                              (12, "Peronospora_tabacina_KT893455"),
    "NC_009384":                             (13, "Phytophthora_ramorum_NC_009384"),
    "AY898627":                              (14, "Phytophthora_infestans_AY898627"),
}

recs = list(SeqIO.parse(gb, "genbank"))
missing = [r.name for r in recs if r.name not in PLAN]
if missing:
    sys.exit(f"LOCUS names not in PLAN, update the table: {missing}")

for rec in sorted(recs, key=lambda r: PLAN[r.name][0]):
    row, label = PLAN[rec.name]
    rec.id = label              # gbdraw prints this beside the track
    rec.name = f"seq{row:02d}"  # LOCUS: GenBank caps this at 16 chars
    rec.description = label
    # gbdraw labels from /product; for CDS and rRNA prefer the short /gene symbol
    # ("nad9", not "NADH dehydrogenase subunit 9") or the figure blows up vertically.
    for ft in rec.features:
        if ft.type in ("CDS", "rRNA") and ft.qualifiers.get("gene"):
            ft.qualifiers["product"] = ft.qualifiers["gene"]
        # P. tabacina KT893455 annotates rps10 as free-text product with no /gene
        # qualifier; the colour table and label whitelist both key on an exact "rps10".
        if ft.type == "CDS" and ft.qualifiers.get("product", [""])[0].lower() == "ribosomal protein s10":
            ft.qualifiers["product"] = ["rps10"]
        elif ft.type == "rRNA":  # records with no /gene: "large subunit ribosomal RNA" -> rnl
            prod = ft.qualifiers.get("product", [""])[0].lower()
            if "large" in prod or "23s" in prod:  ft.qualifiers["product"] = ["rnl"]
            elif "small" in prod or "16s" in prod: ft.qualifiers["product"] = ["rns"]
    base = f"{outdir}/{row:02d}"
    SeqIO.write(rec, base + ".gb", "genbank")
    SeqIO.write(rec, base + ".fna", "fasta")
    print(f"{row:2d}  {len(rec):>6} bp  {label}")
PY

cd "$OUT"
GBS=(split/*.gb); FNAS=(split/*.fna)

# 2. blastn each adjacent pair. dc-megablast, not the megablast default: these
#    genomes are cross-genus and megablast misses most of the homology.
BLASTS=()
for ((i=0; i<${#FNAS[@]}-1; i++)); do
  q="${FNAS[i]}"; s="${FNAS[i+1]}"
  b="blast/$(basename "${q%.fna}")_$(basename "${s%.fna}").tsv"
  blastn -task dc-megablast -query "$q" -subject "$s" -outfmt 6 \
         -evalue 1e-5 -max_target_seqs 5000 > "$b"
  BLASTS+=("$b")
done
wc -l blast/*.tsv | tail -1

# 3. draw
# Only accessory ORFs are labelled. Labelling every gene symbol needs 308 mm of
# height at this font size, which no Nature page fits.
#
# Sized for Nature Plants: at the 180 mm double-column width this renders label
# text at 5.1 pt (their range is 5-7 pt) in a 177 mm tall figure. The rps10 legend
# entry widens the legend column, so the canvas had to come back down to hold 5 pt. Font size is in
# canvas units, so it only means anything relative to GBDRAW_WIDTH: printed pt =
# font/svg_width*180/25.4*72. Raising the width or lowering the font drops below
# their 5 pt floor -- 2800/41 is the limit, and this is already near it.
# gbdraw 0.13 hardcodes that canvas width at 2000 px; gbdraw-wide.py makes it settable.
GBDRAW_WIDTH="${GBDRAW_WIDTH:-2600}" GBDRAW_LABEL_STROKE=2.2 python "$HERE/gbdraw-wide.py" \
  --gbk "${GBS[@]}" -b "${BLASTS[@]}" \
  --align_center --separate_strands \
  --show_labels all --resolve_overlaps \
  --label_whitelist "$HERE/mt-label-orf-only.tsv" \
  -t "$HERE/mt-rps10-color.tsv" \
  --identity 60 --alignment_length 300 \
  --comparison_height 10 --feature_height 20 \
  --block_stroke_width 0 --line_stroke_width 2 \
  --label_font_size 41 --definition_font_size 41 \
  --scale_font_size 35 --legend_font_size 37 \
  -o "mt_linkage"

# 4. patch the SVG: retypeset in Arial and bold the three genomes assembled here.
#    gbdraw's --definition_line_style sets a whole line for every record, so there
#    is no per-record bold switch. Their names are shorter than the longest label,
#    so bolding cannot overflow left.
#    The font-family rewrite is what makes bold render at all: gbdraw emits a
#    QUOTED list led by 'Liberation Sans', and cairosvg will not fall through that
#    to Arial's bold face when Liberation Sans is not installed -- the weight is
#    silently ignored. Arial is metrically identical, so no glyph shifts, and it is
#    what Nature asks for anyway.
python - <<'PY2'
import re

STUDY = {
    "Pseudoperonospora_humuli_OR502AA",
    "Pseudoperonospora_cubensis_SC1982",
    "Pseudoperonospora_cubensis_MSU1",
}

LABELS = [
    "Pythium_insidiosum_NC_027966",
    "Plasmopara_halstedii_NC_063805",
    "Plasmopara_viticola_NC_045922",
    "Bremia_lactucae_NC_040179",
    "Peronosclerospora_sorghi_NC_070108",
    "Pseudoperonospora_humuli_OR502AA",
    "Pseudoperonospora_humuli_NC_042478",
    "Pseudoperonospora_cubensis_SC1982",
    "Pseudoperonospora_cubensis_MSU1",
    "Pseudoperonospora_cubensis_NC_027859",
    "Peronospora_belbahrii_NC_063790",
    "Peronospora_tabacina_KT893455",
    "Phytophthora_ramorum_NC_009384",
    "Phytophthora_infestans_AY898627",
]

svg = open("mt_linkage.svg").read()

svg, n = re.subn(r'font-family="[^"]*"', 'font-family="Arial, Helvetica, Liberation Sans, sans-serif"', svg)
assert n, "no font-family attributes found"

for name in LABELS:
    parts = name.split("_", 2)
    binomial = f"{parts[0]} {parts[1]}"
    acc = "MSU-1" if parts[2] == "MSU1" else parts[2]
    weight = "bold" if name in STUDY else "normal"
    formatted = f'<tspan font-style="italic">{binomial}</tspan> {acc}'
    svg, n = re.subn(
        r'(<text[^>]*)font-weight="[^"]*"([^>]*>)%s(</text>)' % re.escape(name),
        rf'\1font-weight="{weight}"\2{formatted}\3',
        svg,
    )
    assert n == 1, f"expected 1 label for {name}, patched {n}"

# Format legend item "repeat_region" -> "repeat region" and highlight rps10
svg = svg.replace(">repeat_region</text>", ">repeat region</text>")
svg, n = re.subn(
    r'(<text[^>]*)font-weight="normal"([^>]*>rps10(?: \(barcode locus\))?</text>)',
    r'\1font-weight="bold"\2',
    svg,
)
assert n == 16, f"expected 14 rps10 labels and 2 legend labels, patched {n}"
open("mt_linkage.svg", "w").write(svg)
PY2

if command -v rsvg-convert >/dev/null 2>&1; then
    rsvg-convert -f png -d 300 -p 300 -b white -o mt_linkage.png mt_linkage.svg
    rsvg-convert -f pdf -b white -o mt_linkage.pdf mt_linkage.svg
else
    python -c "import cairosvg; cairosvg.svg2png(url='mt_linkage.svg', write_to='mt_linkage.png', background_color='white', scale=1.2); cairosvg.svg2pdf(url='mt_linkage.svg', write_to='mt_linkage.pdf')"
fi

echo "-> $OUT/mt_linkage.svg (+ .png)"

# 5. mirror the PDF/PNG figure + intermediates into the repo
mkdir -p "$REPO_ROOT/data/mt_linkage"
mkdir -p "$REPO_ROOT/figures"
cp mt_linkage.pdf "$REPO_ROOT/figures/Figure_6.pdf"
cp mt_linkage.png "$REPO_ROOT/figures/Figure_6.png"
cp -a split blast "$REPO_ROOT/data/mt_linkage/"
python3 "$HERE/summarize-mitogenomes.py" --gb "$GB" --outdir "$REPO_ROOT/data/mt_linkage"
echo "-> Figure_6.pdf and Figure_6.png in $REPO_ROOT/figures/; intermediate tables in data/mt_linkage/"
