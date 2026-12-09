#!/usr/bin/env python3
"""Render Figure 3 (static PDF + PNG) and targetasm's animated SVG from the shared nf-metro .mmd source."""

from pathlib import Path
import shutil
import subprocess
import tempfile

HERE = Path(__file__).resolve().parent
REPO_ROOT = HERE.parents[1]
FIG_DIR = REPO_ROOT / "figures"
TARGETASM_DIR = REPO_ROOT.parent / "targetasm" / "image"


def main() -> None:
    nf_metro = shutil.which("nf-metro")
    rsvg = shutil.which("rsvg-convert")
    if not nf_metro:
        raise SystemExit("nf-metro (>=3.3) is required on PATH (pip install nf-metro)")
    if not rsvg:
        raise SystemExit("rsvg-convert is required on PATH")

    mmd = TARGETASM_DIR / "targetasm.mmd" if (TARGETASM_DIR / "targetasm.mmd").is_file() else HERE / "targetasm.mmd"
    FIG_DIR.mkdir(parents=True, exist_ok=True)

    with tempfile.TemporaryDirectory(prefix="nf-metro-fig3-") as tmp:
        static_svg = Path(tmp) / "Figure_3_static.svg"
        subprocess.run(
            [
                nf_metro,
                "render",
                str(mmd),
                "--mode",
                "light",
                "--no-animate",
                "--no-dark-mode-css",
                "--no-chrome-css",
                "--no-self-color-scheme",
                "--validate",
                "--strict",
                "--scale",
                "3",
                "-o",
                str(static_svg),
                "-o",
                str(FIG_DIR / "Figure_3.png"),
            ],
            check=True,
        )
        subprocess.run([rsvg, "-f", "pdf", "-o", str(FIG_DIR / "Figure_3.pdf"), str(static_svg)], check=True)

    if TARGETASM_DIR.is_dir():
        shutil.copyfile(mmd, HERE / "targetasm.mmd")
        subprocess.run(
            [
                nf_metro,
                "render",
                str(mmd),
                "--animate",
                "--validate",
                "--strict",
                "-o",
                str(TARGETASM_DIR / "targetasm-pipeline.svg"),
            ],
            check=True,
        )


if __name__ == "__main__":
    main()
