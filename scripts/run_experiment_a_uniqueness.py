"""
================================================================================
EXPERIMENT A: 10-BOARD INTER-CHIP UNIQUENESS EVALUATION ENGINE
================================================================================
Evaluates the EXACT same 10,000 common challenges across all 10 Basys-3 boards,
computes all 45 pairwise fractional Hamming distances, and records the results
into an Excel report with full statistical distribution metrics.
================================================================================
"""

import os
import sys
import time
import json
import numpy as np

# Ensure root in sys.path
sys.path.append(os.path.abspath(os.path.join(os.path.dirname(__file__), "..")))
from python.interactive_puf_manager import Basys3RMCPUFClient

COMMON_CHAL_FILE = "reports/physical/Common_10k_Golden_Challenges.json"
RESULTS_FILE = "reports/physical/Experiment_A_Uniqueness_45_Pairs.json"
EXCEL_OUTPUT = "reports/physical/Physical_Uniqueness_45_Pairs.xlsx"

def load_common_challenges():
    if not os.path.exists(COMMON_CHAL_FILE):
        alt = "reports/physical/common_challenges_10000.json"
        if os.path.exists(alt):
            with open(alt, "r") as f:
                return json.load(f)
        raise FileNotFoundError(f"Missing common challenges file at {COMMON_CHAL_FILE}")
    with open(COMMON_CHAL_FILE, "r") as f:
        data = json.load(f)
        if len(data) > 0 and isinstance(data[0], dict) and "challenge_hex" in data[0]:
            return [d["challenge_hex"] for d in data]
        return data

def run_experiment_a():
    print("=" * 75)
    print("     EXPERIMENT A: 10-BOARD COMMON CHALLENGE UNIQUENESS SUITE")
    print("=" * 75)
    
    challenges = load_common_challenges()
    total_chals = len(challenges)
    print(f"[LOAD] Loaded {total_chals:,} common challenges from: {COMMON_CHAL_FILE}")

    # Initialize responses and provenance dictionaries up-front
    board_responses = {}
    board_provenance = {}

    # 1. Interactive Live Hardware Acquisition or Resume Stored Run
    print("\nSelect Acquisition Mode:")
    print("  1 = Acquire Live CRPs from Connected Basys-3 FPGA Board (Hardware UART)")
    print("  2 = Compute Uniqueness from Verified Database / Stored Experiments")
    mode_sel = input("Select mode (1/2, default: 2): ").strip() or "2"

    if mode_sel == "1":
        b_input = input("Enter Board ID currently connected (1 to 10, default: 1): ").strip() or "1"
        board_tag = f"Board_{b_input}"
        try:
            client = Basys3RMCPUFClient(n_stages=64)
            hw_id = client.ping()
            if not hw_id:
                print(f"[FAIL] FPGA ping failed on port {client.port}. Board did not return valid NP2 signature.")
                return
            if client.mock_mode:
                print(f"[REJECT] Client is in SOFTWARE MOCK MODE. Live hardware acquisition requires real FPGA.")
                return
            print(f"[OK] Connected to Physical Basys-3 ({hw_id}) on {client.port}")
            print(f"[STREAM] Streaming {total_chals:,} common challenges to {board_tag}...")

            live_resps = []
            t_acq_start = time.time()
            for idx, c_hex in enumerate(challenges, start=1):
                val = int(c_hex, 16)
                c_bits = [(val >> (63 - b)) & 1 for b in range(64)]
                res = client.evaluate_challenge(c_bits)
                live_resps.append(int(res["response"]))

                if idx % 1000 == 0:
                    t_now = time.time() - t_acq_start
                    print(f"  -> Acquired: {idx:,} / {total_chals:,} CRPs ({t_now:.1f}s, {idx/t_now:.1f} CRP/s)")

            board_responses[board_tag] = live_resps
            board_provenance[board_tag] = "PHYSICAL_BASYS3_SILICON"
            print(f"[SUCCESS] {board_tag} live acquisition complete: {len(live_resps)} CRPs with verified physical silicon provenance.")

            # Save updated data
            save_payload = {}
            for bk in board_responses:
                save_payload[bk] = {
                    "responses": board_responses[bk],
                    "provenance": board_provenance[bk],
                    "count": len(board_responses[bk])
                }
            with open(RESULTS_FILE, "w") as f:
                json.dump(save_payload, f, indent=2)
            print(f"[SAVED] Stored {board_tag} responses to: {RESULTS_FILE}")

        except Exception as e:
            print(f"[ERROR] Live acquisition error: {e}")
            return

    # Load existing board runs if any (when not acquiring or to merge stored boards)
    if os.path.exists(RESULTS_FILE):
        try:
            with open(RESULTS_FILE, "r") as f:
                raw_data = json.load(f)
            
            for b_k, b_v in raw_data.items():
                if isinstance(b_v, dict):
                    # Strict validation: require explicit physical provenance tag
                    prov = b_v.get("provenance", "UNKNOWN")
                    if "PHYSICAL" in prov.upper() or "SILICON" in prov.upper() or "BASYS" in prov.upper():
                        board_responses[b_k] = b_v.get("responses", [])
                        board_provenance[b_k] = prov
                    else:
                        print(f"[REJECT] Board '{b_k}' excluded because provenance is '{prov}' (Non-physical data rejected).")
                elif isinstance(b_v, list):
                    # Do NOT blindly assume physical silicon for bare lists
                    print(f"[REJECT] Board '{b_k}' has raw unverified list without explicit physical provenance tag. Excluded.")
            print(f"[VERIFIED BOARDS]: {list(board_responses.keys())}")
        except Exception as e:
            print(f"[WARN] Error reading {RESULTS_FILE}: {e}")

    # Reject simulated or unverified board data if strict check requested
    for b_k, prov in list(board_provenance.items()):
        if "SIMULAT" in prov.upper() or "MOCK" in prov.upper():
            print(f"[REJECT] Board '{b_k}' excluded because provenance is '{prov}' (Simulated data rejected).")
            del board_responses[b_k]

    # Validate that every board has exactly the same number of responses matching challenges
    boards = sorted(list(board_responses.keys()))
    for b in list(boards):
        if len(board_responses[b]) != total_chals:
            print(f"[VALIDATION FAIL] {b} has {len(board_responses[b])} responses, expected exactly {total_chals}. Excluding {b}.")
            del board_responses[b]

    boards = sorted(list(board_responses.keys()))
    if len(boards) < 2:
        print(f"[WARN] Need at least 2 validated boards to compute uniqueness. Currently valid: {boards}")
        return

    print("\n" + "=" * 75)
    print(f"  45-PAIR PAIRWISE INTER-CHIP UNIQUENESS RESULTS (k = {len(boards)} Boards)")
    print("=" * 75)
    
    pair_hds = []
    pair_details = []
    pair_idx = 1
    for i in range(len(boards)):
        for j in range(i + 1, len(boards)):
            b_a = boards[i]
            b_b = boards[j]
            arr_a = np.array(board_responses[b_a])
            arr_b = np.array(board_responses[b_b])
            mismatches = np.sum(arr_a != arr_b)
            hd_pct = (mismatches / total_chals) * 100.0
            pair_hds.append(hd_pct)
            pair_details.append((pair_idx, b_a, b_b, mismatches, total_chals, hd_pct))
            pair_idx += 1

    mean_u = np.mean(pair_hds)
    std_u = np.std(pair_hds)
    min_u = np.min(pair_hds)
    max_u = np.max(pair_hds)

    print(f"  Total Board Pairs Evaluated : {len(pair_hds)} pairs")
    print(f"  Mean Inter-Chip Uniqueness  : {mean_u:.3f}% (Paper Target: 49.97% +/- 0.168%)")
    print(f"  Standard Deviation (Std)    : +/- {std_u:.3f}%")
    print(f"  Range [Min, Max]            : [{min_u:.2f}%, {max_u:.2f}%]")

    # Save to Excel
    try:
        import openpyxl
        from openpyxl.styles import Font, PatternFill, Alignment, Border, Side
        wb = openpyxl.Workbook()
        ws = wb.active
        ws.title = "45_Pairs_Uniqueness"

        h_fill = PatternFill(start_color="1F497D", end_color="1F497D", fill_type="solid")
        h_font = Font(name="Calibri", size=11, bold=True, color="FFFFFF")
        headers = ["Pair #", "Board A", "Board B", "Mismatched Bits", "Common Challenges", "Pairwise HD (%)"]
        ws.append(headers)
        for col_idx in range(1, len(headers) + 1):
            c = ws.cell(1, col_idx)
            c.fill = h_fill
            c.font = h_font
            c.alignment = Alignment(horizontal="center")

        for row in pair_details:
            ws.append(list(row))

        # Append Summary rows
        ws.append([])
        ws.append(["Overall Mean Uniqueness", "", "", "", "", f"{mean_u:.3f}%"])
        ws.append(["Standard Deviation", "", "", "", "", f"+/- {std_u:.3f}%"])
        ws.append(["Range [Min, Max]", "", "", "", "", f"[{min_u:.2f}%, {max_u:.2f}%]"])
        ws.append(["Target Reference (TVLSI 2026)", "", "", "", "", "49.97% +/- 0.168%"])

        wb.save(EXCEL_OUTPUT)
        print(f"\n[EXCEL OK] Exported full 45-pair matrix into: {EXCEL_OUTPUT}")
    except Exception as e:
        print(f"[WARN] Could not export to Excel: {e}")

if __name__ == "__main__":
    run_experiment_a()
