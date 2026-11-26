#!/usr/bin/env bash
# Independent reciprocal coverage check; MUMmer coordinates include small gaps.
set -euo pipefail
root="${1:?RUN_ROOT required}"
out="$root/results/ua202013-comparison/mummer"
mkdir -p "$out"
[[ ! -e "$out/COMPLETE" ]] || exit 0
export LD_LIBRARY_PATH="${MUMMER_LIB_DIR:?Set the compatible C++ library directory}:${LD_LIBRARY_PATH:-}"
bin="$root/tools/mummer-3.23"
cd "$out"
gzip -dc "$root/inputs/UA202013.reference.fasta.gz" > reference.fasta
gzip -dc "$root/inputs/UA202013.targetasm.nuclear.fasta.gz" > query.fasta
sha256sum reference.fasta query.fasta "$bin"/{nucmer,mummer,delta-filter,show-coords} > input-tool.sha256
perl "$bin/nucmer" --version > nucmer.version.txt
perl "$bin/nucmer" --maxmatch --minmatch=40 --mincluster=500 --prefix=reference-vs-query reference.fasta query.fasta
for identity in 95 99; do
    for length in 1000 10000; do
        for mode in all many-to-many one-to-one; do
            options=()
            case "$mode" in many-to-many) options=(-m) ;; one-to-one) options=(-1) ;; esac
            name="id${identity}-len${length}-${mode}"
            "$bin/delta-filter" "${options[@]}" -i "$identity" -l "$length" reference-vs-query.delta > "$name.delta"
            "$bin/show-coords" -THrcl "$name.delta" > "$name.coords.tsv"
        done
    done
done
python3 "$root/code/summarize-mummer-coordinates.py" --directory "$out" \
    --query query.fasta --reference reference.fasta
date -u +%FT%TZ > COMPLETE
