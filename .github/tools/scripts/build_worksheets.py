#!/usr/bin/env python3
"""Build a multi-sheet Excel (.xlsx) workbook from the toolkit CSV templates.

Intended for non-technical compliance, legal, and procurement teams using
Microsoft Excel, Google Sheets (File -> Import), or LibreOffice Calc.
"""

from __future__ import annotations

import csv
from pathlib import Path

from openpyxl import Workbook
from openpyxl.styles import Alignment, Font, PatternFill
from openpyxl.utils import get_column_letter

ROOT_DIR = Path(__file__).resolve().parents[3]
OUTPUT_PATH = ROOT_DIR / "toolkit" / "starter-pack" / "eu-ai-act-sme-worksheets.xlsx"

SHEETS = [
    ("AI System Inventory", ROOT_DIR / "toolkit" / "templates" / "ai-system-inventory.csv"),
    ("Evidence Pack Index", ROOT_DIR / "toolkit" / "templates" / "evidence-pack-index.csv"),
    ("Vendor Comparison", ROOT_DIR / "toolkit" / "vendor-pack" / "templates" / "vendor-comparison-matrix.csv"),
    ("Vendor Scoring", ROOT_DIR / "toolkit" / "vendor-pack" / "templates" / "vendor-scoring-worksheet.csv"),
    ("Starter Pack Index", ROOT_DIR / "toolkit" / "starter-pack" / "starter-pack-index.csv"),
]

HEADER_FILL = PatternFill(start_color="0F172A", end_color="0F172A", fill_type="solid")
HEADER_FONT = Font(color="FFFFFF", bold=True, size=11)
BODY_FONT = Font(size=10)
TITLE_FONT = Font(bold=True, size=14, color="0F172A")


def add_overview_sheet(wb: Workbook) -> None:
    ws = wb.active
    ws.title = "Overview"
    rows = [
        ("EU AI Act Toolkit — SME Governance Worksheets", ""),
        ("", ""),
        ("How to use this workbook", ""),
        ("Microsoft Excel / LibreOffice", "Open directly and fill in each tab for your organization."),
        ("Google Sheets", "Upload to Google Drive -> Open with Google Sheets (or File -> Import)."),
        ("Notion", "Import individual CSVs from toolkit/templates/ or paste tables into a Notion database."),
        ("", ""),
        ("Included Worksheets", "Source CSV"),
        *[(title, str(path.relative_to(ROOT_DIR))) for title, path in SHEETS],
        ("", ""),
        ("Disclaimer", "Internal readiness documentation aid for SMEs. Not legal advice; does not guarantee compliance."),
    ]
    for row_idx, (col_a, col_b) in enumerate(rows, start=1):
        c1 = ws.cell(row=row_idx, column=1, value=col_a)
        c2 = ws.cell(row=row_idx, column=2, value=col_b)
        if row_idx == 1:
            c1.font = TITLE_FONT
        elif col_a in ("How to use this workbook", "Included Worksheets"):
            c1.font = HEADER_FONT
            c2.font = HEADER_FONT
            c1.fill = HEADER_FILL
            c2.fill = HEADER_FILL
        else:
            c1.font = Font(bold=bool(col_a and col_b), size=10)
            c2.font = BODY_FONT
    ws.column_dimensions["A"].width = 32
    ws.column_dimensions["B"].width = 76


def add_csv_sheet(wb: Workbook, title: str, csv_path: Path) -> None:
    ws = wb.create_sheet(title=title)
    with csv_path.open("r", encoding="utf-8", newline="") as handle:
        rows = list(csv.reader(handle))

    if not rows:
        return

    col_widths: dict[int, int] = {}
    for row_idx, row in enumerate(rows, start=1):
        for col_idx, value in enumerate(row, start=1):
            cell = ws.cell(row=row_idx, column=col_idx, value=value)
            if row_idx == 1:
                cell.fill = HEADER_FILL
                cell.font = HEADER_FONT
                cell.alignment = Alignment(horizontal="left", vertical="center", wrap_text=True)
            else:
                cell.font = BODY_FONT
                cell.alignment = Alignment(vertical="top", wrap_text=True)
            col_widths[col_idx] = max(col_widths.get(col_idx, 12), min(len(str(value)) + 4, 48))

    ws.freeze_panes = "A2"
    ws.auto_filter.ref = f"A1:{get_column_letter(len(rows[0]))}{len(rows)}"
    for col_idx, width in col_widths.items():
        ws.column_dimensions[get_column_letter(col_idx)].width = width


def main() -> None:
    wb = Workbook()
    add_overview_sheet(wb)
    for title, csv_path in SHEETS:
        if csv_path.exists():
            add_csv_sheet(wb, title, csv_path)
    OUTPUT_PATH.parent.mkdir(parents=True, exist_ok=True)
    wb.save(OUTPUT_PATH)
    print(f"Generated {OUTPUT_PATH.relative_to(ROOT_DIR)}")


if __name__ == "__main__":
    main()
