#!/usr/bin/env python3
"""Generate OTTOYARD's fillable recovery packet. Install reportlab to render."""
import argparse
import json
from pathlib import Path

from reportlab.lib import colors
from reportlab.lib.pagesizes import letter
from reportlab.pdfbase.pdfmetrics import stringWidth
from reportlab.pdfgen.canvas import Canvas

# Each form field has a stable key, label, and optional PDF field height.
PAGES = [
    {
        "slug": "intake",
        "title": "Vehicle incident & triage intake",
        "intro": "Record the vehicle's first alert and the attendant's response. Keep vehicle-reported details separate from what a person confirms.",
        "sections": [
            ("Case and vehicle", [
                [("case_id", "Case ID"), ("mission_id", "Recovery mission ID, if assigned")],
                [("fleet", "Fleet owner / operator"), ("asset", "Fleet vehicle ID / plate and state")],
                [("vin", "VIN"), ("vehicle", "Year / make / model")],
            ]),
            ("Vehicle alert", [
                [("alert_id", "Alert ID / telemetry reference"), ("alert_type", "Alert type / vehicle state")],
                [("occurred_at", "Vehicle event time + zone"), ("received_at", "System received time + zone")],
                [("location", "Street, city, state or coordinates"), ("location_quality", "Location source / accuracy, if known")],
                [("reported_facts", "What the vehicle reported (fault, condition, reason for tow)", 48)],
            ]),
            ("Attendant acknowledgment and assessment", [
                [("attendant", "Attendant name / operator ID"), ("ack_at", "Acknowledged time + zone")],
                [("safety", "Injury, immediate hazard, or spill: yes / no / unknown; action taken", 44)],
                [("dispatch_action", "Decision and immediate actions (including escalation if applicable)", 48)],
                [("agency_ref", "Responding agency / report reference"), ("evidence_ref", "Photos, video, telemetry or witness references")],
            ]),
        ],
    },
    {
        "slug": "custody",
        "title": "Recovery & custody handoff",
        "intro": "Document vehicle condition at pickup and delivery. Record who had custody, where it changed, and when.",
        "sections": [
            ("Recovery assignment", [
                [("case_id", "Case ID"), ("mission_id", "Recovery mission ID")],
                [("operator", "Recovery operator / company"), ("operator_ref", "Operator ID / tow ticket")],
                [("assigned_at", "Assigned time + zone"), ("arrived_at", "On scene time + zone")],
            ]),
            ("Pickup and transport", [
                [("pickup", "Pickup address / location"), ("secured_at", "Vehicle secured time + zone")],
                [("pickup_condition", "Pickup condition, pre-existing damage, keys and items; evidence IDs", 55)],
                [("departed_at", "Departed pickup time + zone"), ("destination", "Destination type and name")],
                [("destination_address", "Depot or approved drop-off: address and space / bay")],
            ]),
            ("Delivery and acknowledgment", [
                [("delivered_at", "Arrival / delivery time + zone"), ("handoff_at", "Custody accepted time + zone")],
                [("released_by", "Released by: name / operator ID"), ("received_by", "Received by: name / role / operator ID")],
                [("delivery_condition", "Delivery condition, differences from pickup, items transferred; evidence IDs", 50)],
                [("receipt_ref", "Receiver acknowledgment / receipt reference"), ("exception", "Handoff exception / follow-up")],
            ]),
        ],
    },
    {
        "slug": "timeline",
        "title": "Incident timeline & evidence",
        "intro": "Use the time the event occurred, with its time zone. Note the source and evidence. If a time is estimated or missing, say so.",
        "sections": [
            ("Record", [[("case_id", "Case ID"), ("mission_id", "Recovery mission ID")]]),
            ("Milestones: time + zone | actor or source | evidence reference", [
                [(f"event_{n}", label)] for n, label in enumerate((
                    "Vehicle alert received", "Attendant acknowledged", "Recovery assigned", "Operator on scene",
                    "Vehicle secured", "Departed pickup", "Arrived at depot / approved drop-off",
                    "Custody accepted", "Case closed or reopened"), 1)
            ]),
            ("Evidence and exceptions", [
                [("evidence", "Evidence IDs, capture time, source, and related milestone", 44)],
                [("corrections", "Timestamp gaps, inconsistencies, corrections, or additional event references", 44)],
            ]),
        ],
    },
    {
        "slug": "closeout",
        "title": "Fleet owner incident report",
        "intro": "Summarize the verified record at closeout. Attach the timeline, custody record, and supporting evidence when available.",
        "sections": [
            ("Case summary", [
                [("case_id", "Case ID"), ("mission_id", "Recovery mission ID")],
                [("fleet", "Fleet owner / operator"), ("asset", "Fleet vehicle ID / VIN reference")],
                [("started_at", "First recorded event time + zone"), ("closed_at", "Closed time + zone")],
                [("narrative", "What happened and what was done (facts only; label unconfirmed information)", 67)],
            ]),
            ("Outcome and follow-up", [
                [("final_location", "Final custody / location"), ("vehicle_status", "Final vehicle status / restrictions")],
                [("follow_up", "Open items, responsible party, and due date if known", 45)],
                [("attachments", "Attachment IDs: timeline, handoff, photos, agency report, tow receipt", 49)],
            ]),
            ("Optional claim reference and review", [
                [("carrier", "Insurer / administrator, if known"), ("claim", "Claim number, if assigned")],
                [("coverage_ref", "Policy / certificate reference, if needed"), ("notified_at", "Insurer notified time + zone, if applicable")],
                [("reviewer", "Prepared / reviewed by"), ("reviewed_at", "Review time + zone")],
            ]),
        ],
    },
]

REFS = (
    ("GSA fleet crash report", "https://www.gsa.gov/reference/forms/motor-vehicle-accident-crash-report"),
    ("FMCSA accident register", "https://www.fmcsa.dot.gov/regulations/accident-register"),
    ("Vehicle transfer record reference", "https://www.tdlr.texas.gov/towing/compliance/vsf/record-keeping.htm"),
)
W, H = letter
LEFT, RIGHT = 43, 569
INK, MUTED, RED = map(colors.HexColor, ("#121927", "#4C5869", "#A91832"))
BORDER, FIELD = map(colors.HexColor, ("#8593A4", "#F5F8FC"))


def field_catalog():
    """Map stable field keys to display labels and limits for data adapters."""
    items = {}
    for page in PAGES:
        for _, rows in page["sections"]:
            for row in rows:
                for key, label, *height in row:
                    field_key = f"{page['slug']}.{key}"
                    if field_key in items:
                        raise ValueError(f"Duplicate field: {field_key}")
                    items[field_key] = {"label": label, "max_length": (400 if height else 110)}
    return items


def validate(values):
    catalog = field_catalog()
    if not isinstance(values, dict):
        raise ValueError("values must be a JSON object")
    for key, value in values.items():
        if key not in catalog or not isinstance(value, str):
            raise ValueError(f"Unknown field or non-text value: {key}")
        if len(value) > catalog[key]["max_length"]:
            raise ValueError(f"Value exceeds field limit: {key}")
        try:
            encoded = value.encode("cp1252")
        except UnicodeEncodeError as exc:
            raise ValueError(f"Unsupported PDF field character: {key}") from exc
        if any(byte < 32 and byte not in (10, 13) for byte in encoded):
            raise ValueError(f"Invalid control character: {key}")
    values = dict(values)
    for name in ("case_id", "mission_id"):
        keys = [f"{page['slug']}.{name}" for page in PAGES]
        populated = {values[key] for key in keys if values.get(key)}
        if len(populated) > 1:
            raise ValueError(f"Conflicting {name} values in one recovery packet")
        if populated:
            for key in keys:
                values[key] = next(iter(populated))
    return values


def wrap(text, font, size, width):
    words, lines, line = text.split(), [], ""
    for word in words:
        test = f"{line} {word}" if line else word
        if line and stringWidth(test, font, size) > width:
            lines.append(line)
            line = word
        else:
            line = test
    return lines + ([line] if line else [])


def rule(canvas, y):
    canvas.setStrokeColor(colors.HexColor("#D7DDE6"))
    canvas.setLineWidth(0.6)
    canvas.line(LEFT, y, RIGHT, y)


def footer(canvas, number):
    rule(canvas, 66)
    canvas.setFont("Helvetica", 8)
    canvas.setFillColor(MUTED)
    canvas.drawString(LEFT, 52, "OTTOYARD  /  Recovery record v1.0  /  Handle as confidential")
    canvas.drawRightString(RIGHT, 52, f"{number} / {len(PAGES)}")
    canvas.drawString(LEFT, 37, "Generic operational record. Not insurer-approved or a substitute for official filings.")
    if number == len(PAGES):
        x = LEFT
        canvas.setFont("Helvetica", 7.6)
        canvas.setFillColor(RED)
        for name, url in REFS:
            canvas.drawString(x, 22, name)
            end = x + stringWidth(name, "Helvetica", 7.6)
            canvas.linkURL(url, (x, 20, end, 31), thickness=0)
            x = end + 19


def render(output, values=None):
    values = validate({} if values is None else values)
    canvas = Canvas(str(output), pagesize=letter, pageCompression=1, invariant=1)
    canvas.setTitle("OTTOYARD | Vehicle Recovery Forms")
    canvas.setAuthor("OTTOYARD")
    for number, page in enumerate(PAGES, 1):
        canvas.setFillColor(RED)
        canvas.rect(LEFT, 744, 23, 3, fill=1, stroke=0)
        canvas.setFont("Helvetica-Bold", 10)
        canvas.setFillColor(INK)
        canvas.drawString(LEFT + 31, 741, "OTTOYARD  /  FLEET RECOVERY")
        canvas.setFillColor(MUTED)
        canvas.drawRightString(RIGHT, 741, f"FORM {number:02d}")
        canvas.setFillColor(INK)
        canvas.setFont("Helvetica-Bold", 25)
        canvas.drawString(LEFT, 702, page["title"])
        canvas.setFont("Helvetica", 10)
        canvas.setFillColor(MUTED)
        for i, line in enumerate(wrap(page["intro"], "Helvetica", 10, RIGHT - LEFT)):
            canvas.drawString(LEFT, 681 - i * 12, line)
        canvas.setFont("Helvetica-Oblique", 8)
        canvas.drawString(LEFT, 652, "Use date, time and UTC offset or zone. Write Unknown or N/A instead of guessing.")
        y = 636
        short_height = 20 if page["slug"] == "timeline" else 23
        for section, rows in page["sections"]:
            canvas.setFillColor(RED)
            canvas.setFont("Helvetica-Bold", 10)
            canvas.drawString(LEFT, y, section.upper())
            y -= 8
            rule(canvas, y)
            y -= 13
            for row in rows:
                gap = 12
                width = (RIGHT - LEFT - (len(row) - 1) * gap) / len(row)
                for i, (key, label, *height) in enumerate(row):
                    field_key = f"{page['slug']}.{key}"
                    size = height[0] if height else short_height
                    x = LEFT + i * (width + gap)
                    canvas.setFillColor(INK)
                    canvas.setFont("Helvetica-Bold", 8.2)
                    if stringWidth(label, "Helvetica-Bold", 8.2) > width:
                        raise ValueError(f"Field label does not fit: {field_key}")
                    canvas.drawString(x, y, label)
                    lower = y - 5 - size
                    assert lower >= 76, f"Field overlaps footer: {field_key}"
                    value = values.get(field_key, "")
                    if not height and ("\n" in value or "\r" in value or stringWidth(value, "Helvetica", 9) > width - 8):
                        raise ValueError(f"Prefill does not fit on printed form: {field_key}")
                    if height and value:
                        paragraphs = value.replace("\r\n", "\n").replace("\r", "\n").split("\n")
                        lines = [line for part in paragraphs for line in (wrap(part, "Helvetica", 9, width - 8) or [""])]
                        if len(lines) > int((size - 6) / 11) or any(stringWidth(line, "Helvetica", 9) > width - 8 for line in lines):
                            raise ValueError(f"Prefill does not fit on printed form: {field_key}; use a continuation reference")
                    canvas.acroForm.textfield(
                        name=field_key, tooltip=label, value=value,
                        x=x, y=lower, width=width, height=size,
                        fontName="Helvetica", fontSize=9, fillColor=FIELD, textColor=INK,
                        borderColor=BORDER, borderStyle="solid", borderWidth=0.65, forceBorder=True,
                        fieldFlags="multiline" if height else "",
                        maxlen=400 if height else 110,
                    )
                y -= 15 + max((entry[2] if len(entry) == 3 else short_height) for entry in row)
            y -= 5
        footer(canvas, number)
        canvas.showPage()
    canvas.save()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path, nargs="?")
    parser.add_argument("--values", type=Path, help="Optional prefill JSON from a verified case record")
    parser.add_argument("--catalog", action="store_true", help="Print the field catalog as JSON")
    args = parser.parse_args()
    if args.catalog:
        print(json.dumps(field_catalog(), indent=2))
    elif args.output:
        values = json.loads(args.values.read_text()) if args.values else None
        render(args.output, values)
    else:
        parser.error("provide an output path or --catalog")


if __name__ == "__main__":
    main()
