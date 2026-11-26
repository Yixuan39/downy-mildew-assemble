#!/usr/bin/env bash
# Compare the published UA202013 nuclear reference with the finalized reassembly.
set -euo pipefail
root="${1:?Usage: compare-ua202013.sh RUN_ROOT}"
bin="$root/tools"
inputs="$root/inputs"
out="$root/results/ua202013-comparison"
mkdir -p "$out"
[[ ! -e "$out/COMPLETE" ]] || { echo "Already complete: $out"; exit 0; }
threads="${SLURM_CPUS_PER_TASK:-8}"
reference="$inputs/UA202013.reference.fasta.gz"
query="$inputs/UA202013.targetasm.nuclear.fasta.gz"
sha256sum "$reference" "$query" "$bin/minimap2" > "$out/input-tool.sha256"
"$bin/minimap2" --version > "$out/minimap2.version.txt"
date -u +%FT%TZ > "$out/started.utc"
for preset in asm5 asm10; do
    "$bin/minimap2" -x "$preset" -c --eqx --secondary=yes -N 100 -t "$threads" \
        "$reference" "$query" > "$out/$preset.paf" 2> "$out/$preset.log"
    for mode in paired block; do
        python3 "$root/code/summarize-assembly-alignment.py" \
            --reference "$reference" --query "$query" --paf "$out/$preset.paf" \
            --identity-mode "$mode" --repeatmasker "$inputs/UA202013.repeatmasker.out" \
            --gff "$inputs/UA202013.helixer.gff" --outdir "$out/$preset.$mode"
    done
done
date -u +%FT%TZ > "$out/COMPLETE"
