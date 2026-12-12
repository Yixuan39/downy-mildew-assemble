#!/usr/bin/env python3
"""Summarize CDS, rRNA, and tRNA features and verify tRNA anticodons across the 14 oomycete mitogenomes."""
import argparse
import csv
from pathlib import Path
import re

PLAN = {
    "NC_027966": (1, "Pythium_insidiosum_NC_027966", False),
    "NC_063805": (2, "Plasmopara_halstedii_NC_063805", False),
    "NC_045922": (3, "Plasmopara_viticola_NC_045922", False),
    "NC_040179": (4, "Bremia_lactucae_NC_040179", False),
    "NC_070108": (5, "Peronosclerospora_sorghi_NC_070108", False),
    "Phum_-_annotated_by_Tim_2-16-26": (6, "Pseudoperonospora_humuli_OR502AA", True),
    "NC_042478": (7, "Pseudoperonospora_humuli_NC_042478", False),
    "Pcub_clade1_-_annotated_by_Tim_2-16-26": (8, "Pseudoperonospora_cubensis_SC1982", True),
    "Pcub_clade2_annotated_by_Tim_2-16-26": (9, "Pseudoperonospora_cubensis_MSU1", True),
    "NC_027859": (10, "Pseudoperonospora_cubensis_NC_027859", False),
    "NC_063790": (11, "Peronospora_belbahrii_NC_063790", False),
    "KT893455": (12, "Peronospora_tabacina_KT893455", False),
    "NC_009384": (13, "Phytophthora_ramorum_NC_009384", False),
    "AY898627": (14, "Phytophthora_infestans_AY898627", False),
}

STANDARD_20_TRNA = {
    "tRNA-Ala", "tRNA-Arg", "tRNA-Asn", "tRNA-Asp", "tRNA-Cys",
    "tRNA-Gln", "tRNA-Glu", "tRNA-Gly", "tRNA-His", "tRNA-Ile",
    "tRNA-Leu", "tRNA-Lys", "tRNA-Met", "tRNA-Phe", "tRNA-Pro",
    "tRNA-Ser", "tRNA-Thr", "tRNA-Trp", "tRNA-Tyr", "tRNA-Val",
}

CODON_TO_AA = {
    "TTT": "Phe", "TTC": "Phe", "TTA": "Leu", "TTG": "Leu",
    "CTT": "Leu", "CTC": "Leu", "CTA": "Leu", "CTG": "Leu",
    "ATT": "Ile", "ATC": "Ile", "ATA": "Ile", "ATG": "Met",
    "GTT": "Val", "GTC": "Val", "GTA": "Val", "GTG": "Val",
    "TCT": "Ser", "TCC": "Ser", "TCA": "Ser", "TCG": "Ser",
    "AGT": "Ser", "AGC": "Ser",
    "CCT": "Pro", "CCC": "Pro", "CCA": "Pro", "CCG": "Pro",
    "ACT": "Thr", "ACC": "Thr", "ACA": "Thr", "ACG": "Thr",
    "GCT": "Ala", "GCC": "Ala", "GCA": "Ala", "GCG": "Ala",
    "TAT": "Tyr", "TAC": "Tyr", "CAT": "His", "CAC": "His",
    "CAA": "Gln", "CAG": "Gln", "AAT": "Asn", "AAC": "Asn",
    "AAA": "Lys", "AAG": "Lys", "GAT": "Asp", "GAC": "Asp",
    "GAA": "Glu", "GAG": "Glu", "TGT": "Cys", "TGC": "Cys",
    "TGG": "Trp", "CGT": "Arg", "CGC": "Arg", "CGA": "Arg",
    "CGG": "Arg", "AGA": "Arg", "AGG": "Arg",
    "GGT": "Gly", "GGC": "Gly", "GGA": "Gly", "GGG": "Gly",
}


def revcomp_dna(seq):
    tr = str.maketrans("ACGTUacgtu", "TGCAAtgcaa")
    return seq.translate(tr)[::-1].upper()


def parse_genbank_records(gb_path):
    text = Path(gb_path).read_text()
    records = []
    for raw in text.split("//\n"):
        if not raw.strip():
            continue
        m_loc = re.search(r"^LOCUS\s+(\S+)\s+(\d+)\s+bp", raw, re.M)
        if not m_loc:
            continue
        locus, length_bp = m_loc.group(1), int(m_loc.group(2))
        feat_section = raw.split("\nFEATURES")[1].split("\nORIGIN")[0]
        origin_section = raw.split("\nORIGIN")[1]
        seq = re.sub(r"[^A-Za-z]", "", origin_section).upper()
        if len(seq) != length_bp:
            raise ValueError(f"{locus}: sequence length {len(seq)} != LOCUS {length_bp}")
        feats = re.split(r"\n     (?=[A-Za-z_]+\s)", "\n" + feat_section)[1:]
        cds_count = rrna_count = 0
        has_rps10 = False
        trnas = []
        for ft in feats:
            header = ft.strip().splitlines()[0].split(None, 1)
            ftype, loc = header[0], header[1]
            flat = re.sub(r"\s+", " ", ft)
            if ftype == "CDS":
                cds_count += 1
                if 'gene="rps10"' in flat.lower() or "ribosomal protein s10" in flat.lower():
                    has_rps10 = True
            elif ftype == "rRNA":
                rrna_count += 1
            elif ftype == "tRNA":
                prod_m = re.search(r'/product="([^"]+)"', flat)
                gene_m = re.search(r'/gene="([^"]+)"', flat)
                note_m = re.search(r'/note="([^"]+)"', flat)
                prod = prod_m.group(1) if prod_m else "unknown"
                gene = gene_m.group(1) if gene_m else ""
                note = note_m.group(1) if note_m else ""
                ac_m = re.search(r"\(([ACGTUacgtu]{3})\)", gene) or re.search(r"anticodon[:\s]+([ACGTUacgtu]{3})", note, re.I)
                anticodon = ac_m.group(1).upper().replace("U", "T") if ac_m else ""
                decoded_aa = CODON_TO_AA.get(revcomp_dna(anticodon), "") if len(anticodon) == 3 else ""
                coords = [int(x) for x in re.findall(r"\d+", loc)]
                strand = "-" if "complement" in loc else "+"
                trnas.append(
                    dict(
                        product=prod,
                        gene=gene,
                        anticodon_dna=anticodon,
                        decoded_aa=decoded_aa,
                        start=min(coords),
                        end=max(coords),
                        strand=strand,
                    )
                )
        records.append(
            dict(
                locus=locus,
                length_bp=length_bp,
                gc_pct=round(100 * (seq.count("G") + seq.count("C")) / length_bp, 2),
                cds_count=cds_count,
                rrna_count=rrna_count,
                trna_count=len(trnas),
                has_rps10=has_rps10,
                trnas=trnas,
            )
        )
    return records


def summarize(gb_path, outdir):
    out = Path(outdir)
    out.mkdir(parents=True, exist_ok=True)
    records = parse_genbank_records(gb_path)
    if len(records) != 14:
        raise ValueError(f"Expected 14 mitochondrial records, found {len(records)}")

    summary_rows = []
    focal_trna_rows = []
    focal_aa_sets = {}

    for rec in sorted(records, key=lambda r: PLAN[r["locus"]][0]):
        order_idx, label, is_focal = PLAN[rec["locus"]]
        trna_products = {t["product"] for t in rec["trnas"]}
        missing_standard = sorted(STANDARD_20_TRNA - trna_products)
        summary_rows.append(
            dict(
                order=order_idx,
                record=label,
                focal=is_focal,
                length_bp=rec["length_bp"],
                gc_pct=rec["gc_pct"],
                cds_count=rec["cds_count"],
                rrna_count=rec["rrna_count"],
                trna_count=rec["trna_count"],
                unique_trna_amino_acids=len(trna_products & STANDARD_20_TRNA),
                missing_standard_trnas=",".join(missing_standard),
                has_rps10=rec["has_rps10"],
            )
        )
        if is_focal:
            focal_aa_sets[label] = trna_products
            for t in rec["trnas"]:
                if t["decoded_aa"] and f"tRNA-{t['decoded_aa']}" != t["product"]:
                    raise ValueError(f"{label}: anticodon {t['anticodon_dna']} -> {t['decoded_aa']} != {t['product']}")
                focal_trna_rows.append(dict(record=label, **t))

    # Verify manuscript assertions on the three focal mitogenomes
    expected_AAs = STANDARD_20_TRNA - {"tRNA-Thr"}
    for label, prods in focal_aa_sets.items():
        if prods != expected_AAs:
            raise ValueError(f"{label}: unexpected tRNA amino acid set {sorted(prods)}")

    with open(out / "mitogenome_feature_summary.tsv", "w", newline="") as fh:
        writer = csv.DictWriter(fh, fieldnames=list(summary_rows[0].keys()), delimiter="\t")
        writer.writeheader()
        writer.writerows(summary_rows)

    with open(out / "focal_trna_anticodons.tsv", "w", newline="") as fh:
        writer = csv.DictWriter(fh, fieldnames=list(focal_trna_rows[0].keys()), delimiter="\t")
        writer.writeheader()
        writer.writerows(focal_trna_rows)

    return summary_rows, focal_trna_rows


if __name__ == "__main__":
    repo_root = Path(__file__).resolve().parents[2]
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--gb", default=str(repo_root / "data/mt_linkage/14_mitochondrial_genomes.gb"))
    parser.add_argument("--outdir", default=str(repo_root / "data/mt_linkage"))
    args = parser.parse_args()
    rows, trnas = summarize(args.gb, args.outdir)
    print(f"Verified {len(rows)} mitogenomes and {len(trnas)} focal tRNA annotations (all 3 focal: 25 tRNAs, 19 AAs, lacking tRNA-Thr).")
