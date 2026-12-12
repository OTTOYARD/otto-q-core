"""Artifact and input checks; run this file directly."""
import tempfile
import unittest
from pathlib import Path

from pypdf import PdfReader, PdfWriter

from generate_recovery_packet import field_catalog, render, validate


class RecoveryPacketTest(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.output = Path(directory.name) / "packet.pdf"

    def test_blank_packet_contains_every_named_field_once(self):
        render(self.output)
        reader = PdfReader(self.output)
        catalog = field_catalog()
        fields = reader.get_fields()
        self.assertEqual(len(reader.pages), 4)
        self.assertEqual(set(fields), set(catalog))
        self.assertTrue(all(not row.get("/V") for row in fields.values()))
        widgets = [
            ref.get_object()
            for page in reader.pages
            for ref in page.get("/Annots")
            if ref.get_object().get("/Subtype") == "/Widget"
        ]
        self.assertEqual(len(widgets), len(catalog))
        self.assertTrue(all(widget["/Rect"][1] >= 76 for widget in widgets))

    def test_verified_fields_round_trip_and_ids_are_consistent(self):
        render(self.output, {
            "intake.case_id": "SYNTHETIC-001",
            "custody.mission_id": "SIM-MISSION-001",
            "intake.received_at": "2026-12-12 01:05 CST (UTC-06:00)",
            "closeout.narrative": "Vehicle reported a loss of propulsion. Attendant confirmed recovery.",
        })
        fields = PdfReader(self.output).get_fields()
        for section in ("intake", "custody", "timeline", "closeout"):
            self.assertEqual(fields[f"{section}.case_id"]["/V"], "SYNTHETIC-001")
            self.assertEqual(fields[f"{section}.mission_id"]["/V"], "SIM-MISSION-001")
        self.assertEqual(fields["intake.received_at"]["/V"], "2026-12-12 01:05 CST (UTC-06:00)")
        self.assertFalse(fields["closeout.claim"].get("/V"))

    def test_a_pdf_reader_can_enter_and_save_text(self):
        render(self.output)
        writer = PdfWriter(clone_from=self.output)
        writer.update_page_form_field_values(
            writer.pages[1], {"custody.received_by": "Example receiving attendant"}, auto_regenerate=False
        )
        edited = self.output.with_name("edited.pdf")
        writer.write(edited)
        saved = PdfReader(edited).get_fields()
        self.assertEqual(saved["custody.received_by"]["/V"], "Example receiving attendant")
        self.assertFalse(saved["intake.attendant"].get("/V"))

    def test_unknown_wrong_type_and_conflicting_ids_are_rejected(self):
        for values in (
            {"unknown.key": "never infer"},
            {"intake.ack_at": 123},
            {"intake.case_id": "A", "closeout.case_id": "B"},
        ):
            with self.assertRaises(ValueError):
                validate(values)

    def test_prefill_refuses_values_that_would_disappear_on_paper(self):
        for fields in (
            {"intake.case_id": "X" * 95},
            {"closeout.narrative": "Word\n" * 12},
        ):
            with self.assertRaisesRegex(ValueError, "does not fit"):
                render(self.output, fields)


if __name__ == "__main__":
    unittest.main()
