# OTTOYARD vehicle recovery forms

Four fillable US Letter forms share one case and mission ID: vehicle incident and triage intake, recovery and custody handoff, timeline and evidence, and fleet-owner closeout. These are general operational records, not approved insurer forms, official filings, or a replacement for either.

## Generate and verify

Install ReportLab for generation and pypdf for the standalone checks in a local virtual environment.

```sh
python docs/operations/recovery-forms/generate_recovery_packet.py OTTOYARD_Vehicle_Recovery_Forms.pdf
python docs/operations/recovery-forms/verify_recovery_packet.py -v
python docs/operations/recovery-forms/generate_recovery_packet.py --catalog
```

Pass `--values path/to/verified-case.json` for a download populated by a trusted case adapter. Values are flat strings keyed by the catalog, for example `intake.case_id` and `closeout.narrative`. The renderer copies a provided case or mission ID to all four pages and rejects inconsistent IDs, unknown keys, and prefill text that would not fit on the printed form. The PDF uses a limited font character set; unsupported characters are rejected rather than replaced. For longer incident narratives or more events than the paper form can hold, use a separate attached continuation with the same case ID and version and include its evidence reference in the packet.

## Source of truth for a future in-app download

- The vehicle alert starts the case. Use the recorded vehicle event time and server receipt time separately; never substitute one for the other.
- Use the authenticated attendant's acknowledgment and the mission event history for milestones. Use operator condition observations for pickup and delivery and include evidence IDs. Do not turn an automatic acknowledgment into a human acknowledgment or infer physical possession from arrival alone.
- Existing OTTO-W stages include `on_site`, `vehicle_secured`, `returning`, `arrived_depot`, `vehicle_delivered`, and `closed`. The generic form allows an approved non-depot drop-off. This does not add a new destination or custody acceptance state to the software.
- Export only a server-authorized, fleet-scoped record. Do not use this generator as an access check or pass a public storage link to evidence. Do not commit generated packets containing any real case data. The blank form fields are editable, not an audit ledger. Preserve the server case version and issue revised copies rather than overwriting a closed record.
- This change adds no live endpoint, database behavior, tow request button, or automatic insurer submission. The integration should read committed events, not trigger recovery.

## Field references

Reviewed December 12, 2026. These references informed field selection and do not establish that a specific rule applies to OTTOYARD.

- [GSA vehicle crash report](https://www.gsa.gov/reference/forms/motor-vehicle-accident-crash-report): vehicle identifiers, incident facts, condition and supporting evidence.
- [FMCSA accident register](https://www.fmcsa.dot.gov/regulations/accident-register): event date, time, location, and references to state or insurance reports.
- [Texas vehicle storage transfer records](https://www.tdlr.texas.gov/towing/compliance/vsf/record-keeping.htm): transfer date, destination and tow operator references.
