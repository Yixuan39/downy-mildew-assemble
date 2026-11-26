#!/usr/bin/env python3
"""Render crisp vector Figure 3 (targetasm pipeline schematic) as SVG, PDF, and PNG."""

from pathlib import Path
import shutil
import subprocess

REPO_ROOT = Path(__file__).resolve().parents[2]
FIG_DIR = REPO_ROOT / "figures"
TARGETASM_IMG = REPO_ROOT.parent / "targetasm" / "image" / "targetasm-pipeline.drawio.png"

SVG = """<?xml version="1.0" encoding="UTF-8"?>
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1120 390" width="1120" height="390">
  <defs>
    <style>
      .box { fill: #ffffff; stroke: #222222; stroke-width: 1.8; rx: 24; ry: 24; }
      .stage-title { font-family: Helvetica, Arial, sans-serif; font-size: 19px; fill: #111111; font-weight: 500; }
      .tool { font-family: Helvetica, Arial, sans-serif; font-size: 15px; fill: #111111; font-weight: 700; text-anchor: middle; }
      .tool-sub { font-family: Helvetica, Arial, sans-serif; font-size: 13px; fill: #333333; font-weight: 600; text-anchor: middle; }
      .legend { font-family: Helvetica, Arial, sans-serif; font-size: 15px; fill: #111111; font-weight: 700; }
      .file-text { font-family: Helvetica, Arial, sans-serif; font-size: 19px; fill: #ffffff; font-weight: 700; text-anchor: middle; }
      .main-line { fill: none; stroke: #18a558; stroke-width: 11; stroke-linecap: round; stroke-linejoin: round; }
      .qc-line { fill: none; stroke: #ef8a47; stroke-width: 11; stroke-linecap: round; stroke-linejoin: round; }
      .node { fill: #ffffff; stroke: #000000; stroke-width: 5.5; }
      .opt-dot { fill: #000000; }
    </style>
  </defs>

  <rect x="0" y="0" width="1120" height="390" fill="#ffffff"/>

  <!-- Stage boxes -->
  <rect class="box" x="14" y="10" width="452" height="205" rx="24" ry="24"/>
  <text class="stage-title" x="36" y="46">Metagenomic draft &amp; read recruitment</text>

  <rect class="box" x="484" y="10" width="210" height="205" rx="24" ry="24"/>
  <text class="stage-title" x="534" y="46">Downsample</text>

  <rect class="box" x="712" y="10" width="276" height="205" rx="24" ry="24"/>
  <text class="stage-title" x="734" y="46">Refine genome assembly</text>

  <rect class="box" x="464" y="232" width="266" height="146" rx="24" ry="24"/>
  <text class="stage-title" x="535" y="270">Quality control</text>

  <!-- QC orange track (drawn underneath nodes) -->
  <path class="qc-line" d="M 212 162 L 212 300 Q 212 328 240 328 L 866 328 Q 894 328 894 300 L 894 122"/>
  <path class="qc-line" d="M 318 162 L 318 300 Q 318 328 346 328"/>
  <path class="qc-line" d="M 776 122 L 776 300 Q 776 328 748 328"/>

  <!-- Main green track -->
  <path class="main-line" d="M 134 122 L 998 122"/>
  <path class="main-line" d="M 146 122 C 172 122, 176 162, 202 162 L 328 162 C 356 162, 366 122, 396 122"/>

  <!-- Input FASTQ file icon -->
  <g transform="translate(24, 70)">
    <path d="M 8 0 L 58 0 L 82 24 L 82 104 Q 82 110 76 110 L 8 110 Q 2 110 2 104 L 2 6 Q 2 0 8 0 Z" fill="#ffffff" stroke="#000000" stroke-width="5.5" stroke-linejoin="round"/>
    <polygon points="56,0 56,26 82,26" fill="#000000"/>
    <rect x="-8" y="36" width="100" height="38" rx="6" ry="6" fill="#000000"/>
    <text class="file-text" x="42" y="62">fastq</text>
  </g>
  <!-- Input start arrow -->
  <polygon points="122,105 122,139 148,122" fill="#000000"/>

  <!-- Output end bar & FASTA file icon -->
  <rect x="998" y="104" width="10" height="36" fill="#000000"/>
  <g transform="translate(1022, 70)">
    <path d="M 8 0 L 58 0 L 82 24 L 82 104 Q 82 110 76 110 L 8 110 Q 2 110 2 104 L 2 6 Q 2 0 8 0 Z" fill="#ffffff" stroke="#000000" stroke-width="5.5" stroke-linejoin="round"/>
    <polygon points="56,0 56,26 82,26" fill="#000000"/>
    <rect x="-8" y="36" width="100" height="38" rx="6" ry="6" fill="#000000"/>
    <text class="file-text" x="42" y="62">fasta</text>
  </g>

  <!-- Process nodes -->
  <!-- metaMDBG -->
  <circle class="node" cx="212" cy="162" r="14"/>
  <text class="tool" x="212" y="200">metaMDBG</text>

  <!-- FCS-GX round 1 -->
  <circle class="node" cx="318" cy="162" r="14"/>
  <text class="tool" x="318" y="200">FCS-GX</text>

  <!-- minimap2 + samtools -->
  <circle class="node" cx="412" cy="122" r="14"/>
  <text class="tool" x="412" y="82">minimap2</text>
  <text class="tool-sub" x="412" y="99">+ samtools</text>

  <!-- rasusa (optional) -->
  <circle class="node" cx="589" cy="122" r="14"/>
  <circle class="opt-dot" cx="589" cy="122" r="6"/>
  <text class="tool" x="589" y="96">rasusa</text>

  <!-- hifiasm -->
  <circle class="node" cx="776" cy="122" r="14"/>
  <text class="tool" x="776" y="96">hifiasm</text>

  <!-- FCS-GX round 2 -->
  <circle class="node" cx="894" cy="122" r="14"/>
  <text class="tool" x="894" y="96">FCS-GX</text>

  <!-- QC node (optional) -->
  <circle class="node" cx="597" cy="328" r="14"/>
  <circle class="opt-dot" cx="597" cy="328" r="6"/>
  <text class="tool" x="597" y="364">compleasm / BUSCO + QUAST</text>

  <!-- Legend -->
  <text class="legend" x="92" y="286" text-anchor="end">Main</text>
  <line x1="108" y1="281" x2="152" y2="281" stroke="#18a558" stroke-width="11"/>

  <text class="legend" x="92" y="318" text-anchor="end">QC</text>
  <line x1="108" y1="313" x2="152" y2="313" stroke="#ef8a47" stroke-width="11"/>

  <text class="legend" x="92" y="354" text-anchor="end">optional</text>
  <circle class="node" cx="130" cy="349" r="13"/>
  <circle class="opt-dot" cx="130" cy="349" r="5.5"/>
</svg>
"""


def main() -> None:
    FIG_DIR.mkdir(parents=True, exist_ok=True)
    rsvg = shutil.which("rsvg-convert")
    if not rsvg:
        raise SystemExit("rsvg-convert is required on PATH")

    svg_tmp = FIG_DIR / ".Figure_3_tmp.svg"
    svg_tmp.write_text(SVG)
    try:
        subprocess.run([rsvg, "-f", "pdf", "-b", "white", "-o", str(FIG_DIR / "Figure_3.pdf"), str(svg_tmp)], check=True)
        subprocess.run(
            [rsvg, "-f", "png", "-d", "300", "-p", "300", "-b", "white", "-o", str(FIG_DIR / "Figure_3.png"), str(svg_tmp)],
            check=True,
        )
        if TARGETASM_IMG.parent.is_dir():
            shutil.copyfile(FIG_DIR / "Figure_3.png", TARGETASM_IMG)
    finally:
        svg_tmp.unlink(missing_ok=True)


if __name__ == "__main__":
    main()
