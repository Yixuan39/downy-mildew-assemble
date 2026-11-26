import importlib.util
from pathlib import Path
import unittest
import tempfile

path = Path(__file__).resolve().parents[1] / 'workflow/assembly-qc/summarize-assembly-alignment.py'
spec = importlib.util.spec_from_file_location('alignment_summary', path)
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
allele_path = path.with_name('check-ua202013-local-alleles.py')
allele_spec = importlib.util.spec_from_file_location('local_alleles', allele_path)
alleles = importlib.util.module_from_spec(allele_spec)
allele_spec.loader.exec_module(alleles)


class AlignmentCoverage(unittest.TestCase):
    def test_union_does_not_double_count_overlapping_mappings(self):
        self.assertEqual(mod.merge([(0, 10), (5, 15), (15, 20), (30, 40)]), [(0, 20), (30, 40)])
        self.assertEqual(mod.complement([(0, 10), (5, 15), (30, 40)], 50), [(15, 30), (40, 50)])

    def test_insertions_and_deletions_are_not_aligned_bases(self):
        row = 'q 12 0 12 + r 11 0 11 10 13 60 cg:Z:5M2I3M1D2M'.split()
        q, r = mod.cigar_blocks(row)
        self.assertEqual(mod.complement(q, 12), [(5, 7)])
        self.assertEqual(mod.complement(r, 11), [(8, 9)])

    def test_reverse_query_coordinates(self):
        row = 'q 12 0 12 - r 11 0 11 10 13 60 cg:Z:5M2I3M1D2M'.split()
        q, r = mod.cigar_blocks(row)
        self.assertEqual(mod.complement(q, 12), [(5, 7)])
        self.assertEqual(mod.complement(r, 11), [(8, 9)])

    def test_impossible_span_is_rejected(self):
        row = 'q 13 0 13 + r 11 0 11 10 13 60 cg:Z:5M2I3M1D2M'.split()
        with self.assertRaises(ValueError):
            mod.cigar_blocks(row)

    def test_large_indel_does_not_discard_homologous_paired_columns(self):
        row = 'q\t12\t0\t12\t+\tr\t11\t0\t11\t10\t13\t60\tcg:Z:5=2I3=1D2=\ttp:A:P\n'
        with tempfile.TemporaryDirectory() as directory:
            paf = Path(directory) / 'alignment.paf'
            paf.write_text(row)
            query, reference = {'q': 'A'*12}, {'r': 'A'*11}
            paired = mod.load_paf(paf, query, reference, 'paired')
            block = mod.load_paf(paf, query, reference, 'block')
            self.assertEqual(mod.coverage(paired, .95, 1)[0], {'q': [(0, 5), (7, 12)]})
            self.assertEqual(mod.coverage(block, .95, 1), ({}, {}))


class LocalAlleleSupport(unittest.TestCase):
    @staticmethod
    def sam(cigar='2000M', flag=0, mapq=60, nm=0):
        return f'read1\t{flag}\tempty\t1001\t{mapq}\t{cigar}\t*\t0\t0\t*\t*\tNM:i:{nm}\n'

    def test_actual_paired_flanks_and_reverse_strand(self):
        self.assertEqual(alleles.flank_support(self.sam(flag=16), 'empty', 2000, 20), {'read1': True})

    def test_reference_span_across_a_large_deletion_is_not_support(self):
        sam = self.sam(cigar='1000M117236D1000M', nm=117236)
        self.assertEqual(alleles.flank_support(sam, 'empty', 2000, 20), {})

    def test_secondary_or_low_quality_mapping_is_not_support(self):
        self.assertEqual(alleles.flank_support(self.sam(flag=256), 'empty', 2000, 20), {})
        self.assertEqual(alleles.flank_support(self.sam(mapq=0), 'empty', 2000, 20), {})

    def test_low_identity_and_duplicate_records_do_not_inflate_support(self):
        self.assertEqual(alleles.flank_support(self.sam(nm=100), 'empty', 2000, 20), {})
        self.assertEqual(len(alleles.flank_support(self.sam()*2, 'empty', 2000, 20)), 1)


if __name__ == '__main__':
    unittest.main()
