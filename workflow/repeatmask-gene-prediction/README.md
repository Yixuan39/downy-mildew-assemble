# Repeat masking and gene prediction

- `hard-mask.sh` (`--array=0-14`): 4 focal nuclear FASTA and 11 published reference FASTA → RepeatModeler/RepeatMasker hard-masked FASTA.
- `helixer.sh` (`--array=0-14`, Hazel GPU): hard-masked FASTA → Helixer GFF3 and protein FASTA via Singularity (`--nv`).
- `extract-transcripts-cds.sh`: Helixer GFF3 and unmasked nuclear FASTA → spliced transcript (`.transcripts.fna`) and CDS (`.cds.fna`) FASTA in `focal/helixer/`.
- `extract-ltr-unknown.sh`: RepeatMasker `.fasta.out` → LTR and unclassified (`Unknown`) repeat coordinates (`.ltr_unknown.tsv`) and sequences (`.ltr_unknown.fna`) in `focal/ltr-unknown/`.

Outputs are in `results/repeatmask-gene-prediction/{focal,references}/`.
