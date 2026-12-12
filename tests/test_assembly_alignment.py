import importlib.util
from pathlib import Path
import tempfile
import unittest

REPO_ROOT = Path(__file__).resolve().parents[1]

align_path = REPO_ROOT / "workflow/assembly-qc/summarize-assembly-alignment.py"
align_spec = importlib.util.spec_from_file_location("alignment_summary", align_path)
mod = importlib.util.module_from_spec(align_spec)
align_spec.loader.exec_module(mod)

mito_path = REPO_ROOT / "workflow/assembly-qc/summarize-mitogenomes.py"
mito_spec = importlib.util.spec_from_file_location("mitogenome_summary", mito_path)
mito = importlib.util.module_from_spec(mito_spec)
mito_spec.loader.exec_module(mito)


class AlignmentCoverageTests(unittest.TestCase):
    def test_union_does_not_double_count_overlapping_mappings(self):
        self.assertEqual(mod.merge([(0, 10), (5, 15), (15, 20), (30, 40)]), [(0, 20), (30, 40)])
        self.assertEqual(mod.complement([(0, 10), (5, 15), (30, 40)], 50), [(15, 30), (40, 50)])

    def test_insertions_and_deletions_are_not_aligned_bases(self):
        row = "q 12 0 12 + r 11 0 11 10 13 60 cg:Z:5M2I3M1D2M".split()
        q, r = mod.cigar_blocks(row)
        self.assertEqual(mod.complement(q, 12), [(5, 7)])
        self.assertEqual(mod.complement(r, 11), [(8, 9)])

    def test_reverse_query_coordinates(self):
        row = "q 12 0 12 - r 11 0 11 10 13 60 cg:Z:5M2I3M1D2M".split()
        q, r = mod.cigar_blocks(row)
        self.assertEqual(mod.complement(q, 12), [(5, 7)])
        self.assertEqual(mod.complement(r, 11), [(8, 9)])

    def test_impossible_span_is_rejected(self):
        row = "q 13 0 13 + r 11 0 11 10 13 60 cg:Z:5M2I3M1D2M".split()
        with self.assertRaises(ValueError):
            mod.cigar_blocks(row)

    def test_large_indel_does_not_discard_homologous_paired_columns(self):
        row = "q\t12\t0\t12\t+\tr\t11\t0\t11\t10\t13\t60\tcg:Z:5=2I3=1D2=\ttp:A:P\n"
        with tempfile.TemporaryDirectory() as directory:
            paf = Path(directory) / "alignment.paf"
            paf.write_text(row)
            query, reference = {"q": "A" * 12}, {"r": "A" * 11}
            paired = mod.load_paf(paf, query, reference, "paired")
            block = mod.load_paf(paf, query, reference, "block")
            self.assertEqual(mod.coverage(paired, 0.95, 1)[0], {"q": [(0, 5), (7, 12)]})
            self.assertEqual(mod.coverage(block, 0.95, 1), ({}, {}))


class MitogenomeSummaryTests(unittest.TestCase):
    def test_focal_mitogenomes_trna_and_feature_counts(self):
        gb = REPO_ROOT / "data/mt_linkage/14_mitochondrial_genomes.gb"
        with tempfile.TemporaryDirectory() as tmp:
            rows, trnas = mito.summarize(gb, tmp)
            self.assertEqual(len(rows), 14)
            self.assertTrue(all(r["has_rps10"] for r in rows))
            by_name = {r["record"]: r for r in rows}
            self.assertEqual(by_name["Pseudoperonospora_cubensis_SC1982"]["length_bp"], 38259)
            self.assertEqual(by_name["Pseudoperonospora_cubensis_SC1982"]["cds_count"], 38)
            self.assertEqual(by_name["Pseudoperonospora_cubensis_MSU1"]["length_bp"], 38561)
            self.assertEqual(by_name["Pseudoperonospora_cubensis_MSU1"]["cds_count"], 39)
            self.assertEqual(by_name["Pseudoperonospora_humuli_OR502AA"]["length_bp"], 39087)
            self.assertEqual(by_name["Pseudoperonospora_humuli_OR502AA"]["cds_count"], 40)
            for focal in (
                "Pseudoperonospora_cubensis_SC1982",
                "Pseudoperonospora_cubensis_MSU1",
                "Pseudoperonospora_humuli_OR502AA",
            ):
                self.assertEqual(by_name[focal]["rrna_count"], 2)
                self.assertEqual(by_name[focal]["trna_count"], 25)
                self.assertEqual(by_name[focal]["unique_trna_amino_acids"], 19)
                self.assertEqual(by_name[focal]["missing_standard_trnas"], "tRNA-Thr")
            self.assertEqual(len(trnas), 75)


if __name__ == "__main__":
    unittest.main()
