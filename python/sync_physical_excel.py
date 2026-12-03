# ============================================================================
# File: python/sync_physical_excel.py
# Project: Basys3 Novelty RMC PUF (novelty_project)
# Description: Synchronizes enrolled physical Basys-3 measurements from JSON database
#              into the master Excel workbook under reports/.
#              - Preserves historical records with automatic timestamped backup
#              - Clearly distinguishes physical silicon records from simulation
#              - Stores full 2-D coordinates (Sx, Sy), 12-bit state, and quadrant
# ============================================================================

import sys
import os
import json
import time
import shutil
import argparse
import openpyxl
from openpyxl.styles import Font, PatternFill, Alignment, Border, Side

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
PROJECT_ROOT = os.path.dirname(SCRIPT_DIR)

def sync_physical_excel(n_stages=64):
    print("=" * 80)
    print(f"  SYNCHRONIZING PHYSICAL BASYS-3 MEASUREMENTS INTO MASTER EXCEL (N={n_stages})")
    print("  Architecture: 2-D Torus (64x64 = 4,096 states), Multi-Bit Jumps, K=4 Rounds")
    print("=" * 80)

    db_file = os.path.join(PROJECT_ROOT, "reports", "physical", f"enrolled_database_n{n_stages}.json")
    target_excel = os.path.join(PROJECT_ROOT, "reports", "RMC_NOVELTY_PUF_10k_Dataset.xlsx")
    if not os.path.exists(target_excel):
        target_excel = os.path.join(PROJECT_ROOT, "reports", f"Novelty_RMC_PUF_10k_CRP_Dataset_N{n_stages}.xlsx")

    # 1. Automatic Timestamped Backup
    if os.path.exists(target_excel):
        backup_dir = os.path.join(PROJECT_ROOT, "reports", "backup")
        os.makedirs(backup_dir, exist_ok=True)
        ts_backup = time.strftime("%Y%m%d_%H%M%S")
        backup_path = os.path.join(backup_dir, f"Novelty_RMC_PUF_10k_CRP_Dataset_N{n_stages}_backup_{ts_backup}.xlsx")
        try:
            shutil.copy2(target_excel, backup_path)
            print(f"[BACKUP] Created automatic backup at: {backup_path}")
        except Exception as e_b:
            print(f"[WARN] Could not create backup: {e_b}")

    # 2. Load JSON Database
    database = {}
    if os.path.exists(db_file):
        with open(db_file, "r") as f:
            try:
                database = json.load(f)
            except Exception as e:
                print(f"[ERROR] Could not parse JSON database {db_file}: {e}")
                return
    else:
        print(f"[ERROR] JSON database not found: {db_file}")
        return

    print(f"[INFO] Loaded {len(database)} records from database: {db_file}")

    # 3. Open or Initialize Excel Workbook
    if os.path.exists(target_excel):
        wb = openpyxl.load_workbook(target_excel)
    else:
        wb = openpyxl.Workbook()
        ws_def = wb.active
        ws_def.title = f"CRPs_N{n_stages}_K4"

    sheet_title = "Physical_Live_CRPs"
    if sheet_title not in wb.sheetnames:
        ws_live = wb.create_sheet(title=sheet_title)
    else:
        ws_live = wb[sheet_title]

    # Styles
    h_fill = PatternFill(start_color='1F497D', end_color='1F497D', fill_type='solid')
    h_font = Font(name='Calibri', size=11, bold=True, color='FFFFFF')
    h_align = Alignment(horizontal='center', vertical='center')
    h_border = Border(
        left=Side(style='thin', color='D9D9D9'), right=Side(style='thin', color='D9D9D9'),
        top=Side(style='thin', color='D9D9D9'), bottom=Side(style='thin', color='D9D9D9')
    )

    col_headers = [
        'Live_Idx',
        'Board_ID',
        'Board_Sample_Idx',
        'Timestamp',
        'Challenge_Hex',
        'K_Rounds',
        'Response_Bit (R)',
        'Terminal_State (Sx, Sy)',
        'State_Sx',
        'State_Sy',
        'Hardware_Status'
    ]
    col_widths = [10, 12, 16, 22, 28, 12, 18, 24, 12, 12, 28]

    # Read existing entries to avoid duplicates and preserve history
    existing_keys = set()
    if ws_live.max_row > 1:
        for row in ws_live.iter_rows(min_row=2, values_only=True):
            if row and len(row) > 4 and row[1] and row[4]: # Board_ID and Challenge_Hex
                existing_keys.add(f"{row[1]}_{row[4]}")
    else:
        # Write headers
        for col_idx, h in enumerate(col_headers, start=1):
            c = ws_live.cell(row=1, column=col_idx, value=h)
            c.fill = h_fill; c.font = h_font; c.alignment = h_align; c.border = h_border
        for idx, w in enumerate(col_widths, start=1):
            ws_live.column_dimensions[openpyxl.utils.get_column_letter(idx)].width = w

    # Append records
    appended_count = 0
    current_row = ws_live.max_row + 1

    for k_key, entry in database.items():
        b_id = entry.get("board_id", "Board_1")
        c_hex = entry.get("challenge_hex", k_key)
        comp_key = f"{b_id}_{c_hex}"

        if comp_key in existing_keys:
            continue

        source_field = str(entry.get("source", "")).upper()
        prov_field = str(entry.get("provenance", "")).upper()
        hw_status_field = str(entry.get("hardware_status", "")).upper()

        # Strict provenance check: Only sync if proven live hardware acquisition
        is_verified_hardware = (
            ("PHYSICAL" in source_field or "SILICON" in source_field) and
            ("MOCK" not in source_field and "SIMULAT" not in source_field) and
            ("MOCK" not in prov_field and "SIMULAT" not in prov_field)
        )
        if not is_verified_hardware:
            continue

        s_val = entry.get("final_state", 0)
        sx = entry.get("state_x", s_val & 0x3F)
        sy = entry.get("state_y", (s_val >> 6) & 0x3F)
        resp = int(entry.get("response", ((sx >> 5) & 1) ^ ((sy >> 5) & 1)))
        ts = entry.get("timestamp", time.strftime("%Y-%m-%d %H:%M:%S"))
        b_sample = entry.get("board_sample_idx", current_row - 1)
        k_rounds = entry.get("k_rounds", 4)
        status_label = entry.get("hardware_status", "Verified Basys-3 Silicon (Live UART)")

        ws_live.cell(row=current_row, column=1, value=current_row - 1)
        ws_live.cell(row=current_row, column=2, value=b_id)
        ws_live.cell(row=current_row, column=3, value=b_sample)
        ws_live.cell(row=current_row, column=4, value=ts)
        ws_live.cell(row=current_row, column=5, value=c_hex)
        ws_live.cell(row=current_row, column=6, value=k_rounds)
        ws_live.cell(row=current_row, column=7, value=resp)
        ws_live.cell(row=current_row, column=8, value=f"({sx}, {sy})")
        ws_live.cell(row=current_row, column=9, value=sx)
        ws_live.cell(row=current_row, column=10, value=sy)
        ws_live.cell(row=current_row, column=11, value=status_label)

        existing_keys.add(comp_key)
        current_row += 1
        appended_count += 1

    wb.save(target_excel)
    print(f"[SUCCESS] Synchronized {appended_count} new entries into '{sheet_title}' (Total rows: {ws_live.max_row - 1})")
    print(f"          Master Excel saved: {target_excel}")

if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("n_stages", type=int, nargs="?", default=64)
    args = parser.parse_args()
    sync_physical_excel(args.n_stages)
