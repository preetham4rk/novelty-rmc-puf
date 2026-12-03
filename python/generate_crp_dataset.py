# ============================================================================
# File: python/generate_crp_dataset.py
# Project: Basys3 Novelty RMC PUF (novelty_project)
# Description: Generates 10,000 Challenge-Response Pairs (CRPs) for Novelty RMC PUF
#              using 2-D Torus (64x64 = 4096 states), Multi-Bit Jumps, and K=4 Multi-Round recursive feedback.
# ============================================================================

import sys
import os
import argparse
import csv
import numpy as np
import openpyxl
from openpyxl.styles import Font, PatternFill, Alignment, Border, Side
from rmc_puf_model import NoveltyRMCPUFModel, generate_random_challenges

def generate_dataset(n_stages=64, num_samples=10000, k_rounds=4, output_dir=None):
    if output_dir is None:
        output_dir = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "reports"))
    os.makedirs(output_dir, exist_ok=True)

    print("=" * 75)
    print(f"  Generating {num_samples} CRPs for Novelty RMC PUF (N={n_stages}, K={k_rounds})...")
    print("=" * 75)

    # 1. Generate random challenges
    challenges = generate_random_challenges(num_samples, n_stages=n_stages, seed=42)

    # 2. Evaluate Novelty RMC PUF (64x64 Toroidal Grid = 4,096 states)
    mx = 64 if n_stages >= 64 else 32
    my = 64 if n_stages >= 64 else 32
    puf = NoveltyRMCPUFModel(n_stages=n_stages, mx=mx, my=my, k_rounds=k_rounds, steps_per_round=32, start_mode=1, seed=123)

    responses, states = puf.evaluate_batch(challenges)

    csv_path  = os.path.join(output_dir, f"Novelty_RMC_PUF_10k_CRP_Dataset_N{n_stages}.csv")
    xlsx_path = os.path.join(output_dir, f"Novelty_RMC_PUF_10k_CRP_Dataset_N{n_stages}.xlsx")

    # Write CSV
    with open(csv_path, 'w', newline='') as f:
        writer = csv.writer(f)
        writer.writerow(["Index", "Challenge_Hex", "Response_Bit", "Final_State_Dec", "State_Sx", "State_Sy", "Rounds"])
        for i in range(num_samples):
            c_bits = "".join(str(b) for b in challenges[i])
            hex_val = hex(int(c_bits, 2))[2:].zfill(n_stages // 4).upper()
            st = int(states[i])
            writer.writerow([i + 1, hex_val, int(responses[i]), st, st % mx, st // mx, k_rounds])

    print(f"Saved CSV:  {csv_path}")

    # Write Styled Excel Workbook
    wb = openpyxl.Workbook()
    ws = wb.active
    ws.title = f"CRPs_N{n_stages}_K{k_rounds}"

    headers = ["Index", "Challenge_Hex", "Response_Bit", "Final_State_Dec", "State_Sx", "State_Sy", "Rounds"]
    ws.append(headers)

    header_font = Font(name="Calibri", size=11, bold=True, color="FFFFFF")
    header_fill = PatternFill(start_color="1F497D", end_color="1F497D", fill_type="solid")

    for col_idx in range(1, len(headers) + 1):
        cell = ws.cell(row=1, column=col_idx)
        cell.font = header_font
        cell.fill = header_fill
        cell.alignment = Alignment(horizontal="center", vertical="center")

    for i in range(num_samples):
        c_bits = "".join(str(b) for b in challenges[i])
        hex_val = hex(int(c_bits, 2))[2:].zfill(n_stages // 4).upper()
        st = int(states[i])
        ws.append([i + 1, hex_val, int(responses[i]), st, st % mx, st // mx, k_rounds])

    # Auto-adjust column widths
    for col in ws.columns:
        max_len = max(len(str(cell.value or '')) for cell in col)
        col_letter = openpyxl.utils.get_column_letter(col[0].column)
        ws.column_dimensions[col_letter].width = max(max_len + 3, 12)

    wb.save(xlsx_path)
    print(f"Saved XLSX: {xlsx_path}")

    uniformity = np.mean(responses) * 100.0
    print(f"\nDataset Generation Summary:")
    print(f" -> Total CRPs:                  {num_samples}")
    print(f" -> Uniformity (Hamming Weight): {uniformity:5.2f}% (Ideal: 50.00%)")
    print(f" -> Unique Terminal States:      {len(np.unique(states))} / {mx * my}")
    print("=" * 75)

if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--n_stages', type=int, default=64)
    parser.add_argument('--num_samples', type=int, default=10000)
    parser.add_argument('--k_rounds', type=int, default=4)
    args = parser.parse_args()

    generate_dataset(n_stages=args.n_stages, num_samples=args.num_samples, k_rounds=args.k_rounds)
