#!/usr/bin/env bash
set -euo pipefail
PROJECT_DATA="${PROJECT_DATA:-/share/callahanlabbio/$USER/downy}"

GENOME_DIR="$PROJECT_DATA/results/assembly-qc/nuclear"
MASK_DIR="$PROJECT_DATA/results/repeatmask-gene-prediction/focal/hardmasked"
RESULT_DIR="$PROJECT_DATA/results/repeatmask-gene-prediction/focal/ltr-unknown"
mkdir -p "$RESULT_DIR"

for out in "$MASK_DIR"/*_masked/*.fasta.out; do
    BASENAME="$(basename "$out" .fasta.out)"
    [[ -s "$GENOME_DIR/$BASENAME.fasta.gz" ]] || continue
    TSV="$RESULT_DIR/$BASENAME.ltr_unknown.tsv"

    awk -v OFS='\t' 'NR > 3 && ($11 ~ /^LTR/ || $11 == "Unknown") {
        split($5, tag, "_")
        printf "%s_rep%06d\t%s\t%d\t%d\t%s\t%d\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n", tag[1], ++n,
          $5, $6, $7, ($9 == "C" ? "-" : "+"), $7 - $6 + 1, $10, $11, $1, $2, $3, $4, $15
      }
      BEGIN { print "repeat_id", "contig", "start", "end", "strand", "length_bp", "repeat_family",
                    "repeat_class", "sw_score", "perc_div", "perc_del", "perc_ins", "rm_id" }' \
      "$out" > "$TSV"

    BED="$(mktemp "$RESULT_DIR/bed.XXXXXX")"
    tail -n +2 "$TSV" |
        awk -v OFS='\t' '{print $2, $3 - 1, $4, $1" "$2":"$3"-"$4"("$5") "$7" "$8, 0, $5}' > "$BED"
    seqkit subseq --bed "$BED" "$GENOME_DIR/$BASENAME.fasta.gz" |
        sed -E 's/^>[^ ]+ />/' > "$RESULT_DIR/$BASENAME.ltr_unknown.fna"
    rm -f "$BED"
done
