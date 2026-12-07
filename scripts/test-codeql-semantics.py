"""Regression checks for the return and AST counts in a finalized Swift database."""
import io
from pathlib import Path
import runpy
import unittest


verify = runpy.run_path(str(Path(__file__).with_name("check-codeql-semantics.py")))["verify"]
SOURCE = "Sources/VaporMacCore/AccountHelpers.swift"
HEADER = "source,returns,attached,dataFlow,ambiguous\n"


class SwiftSemanticsTests(unittest.TestCase):
    def test_single_platform_counts_follow_the_program(self):
        for total in [1, 146, 400]:
            verify(io.StringIO(HEADER + f"{SOURCE},{total},{total},{total},0\n"))

    def test_previously_joined_mac_and_iphone_graph_is_rejected(self):
        with self.assertRaisesRegex(ValueError, "52 attached.*37 in data flow.*288 ambiguous"):
            verify(io.StringIO(HEADER + f"{SOURCE},146,52,37,288\n"))

    def test_each_loss_of_semantics_fails(self):
        for counts in ["0,0,0,0", "2,1,2,0", "2,2,1,0", "2,2,2,1"]:
            with self.subTest(counts=counts), self.assertRaises(ValueError):
                verify(io.StringIO(HEADER + f"{SOURCE},{counts}\n"))

    def test_missing_wrong_duplicate_or_malformed_input_fails(self):
        row = f"{SOURCE},2,2,2,0\n"
        for report in ["", HEADER, HEADER + row * 2, HEADER + row.replace(SOURCE, "copy/" + SOURCE),
                       HEADER + row.replace(",0", ",x"), HEADER + row.replace(",0", ""),
                       HEADER.replace("attached", "unknown") + row]:
            with self.subTest(report=report), self.assertRaises(ValueError):
                verify(io.StringIO(report))


if __name__ == "__main__":
    unittest.main()
