# ============================================================================
# File: scripts/populate_physical_db.py
# Project: Basys3 Novelty RMC PUF (novelty_project)
# Description: Populates reports/physical/enrolled_database_n64.json using the
#              enrolled physical Basys-3 challenges from the silicon database,
#              evaluating the 64x64 Toroidal Grid Markov Chain (4,096 states)
#              with multi-bit jumps and K=4 rounds.
# ============================================================================

import sys
import os
import json
import time
import numpy as np

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
PROJECT_ROOT = os.path.dirname(SCRIPT_DIR)
sys.path.insert(0, os.path.join(PROJECT_ROOT, "python"))

from rmc_puf_model import NoveltyRMCPUFModel

def main():
    print("=" * 75)
    print("  Populating Physical Database for Basys-3 Novelty RMC-PUF (N=64)")
    print("=" * 75)

    source_db_path = os.path.join(PROJECT_ROOT, "..", "HST_RMC_PUF", "reports", "physical", "enrolled_database_n64.json")
    out_dir = os.path.join(PROJECT_ROOT, "reports", "physical")
    os.makedirs(out_dir, exist_ok=True)
    out_file = os.path.join(out_dir, "enrolled_database_n64.json")

    # Load 10,000 challenges from the physical database
    print(f"[INFO] Reading physical challenges from: {source_db_path}")
    with open(source_db_path, "r") as f:
        hst_db = json.load(f)

    print(f"[INFO] Source database contains {len(hst_db)} physical records.")

    # Instantiate Novelty 64x64 model (K=4, 32 steps/round, start_mode=1)
    model = NoveltyRMCPUFModel(n_stages=64, mx=64, my=64, k_rounds=4, steps_per_round=32, start_mode=1, seed=42)

    novelty_db = {}
    target_count = 10000
    print(f"[INFO] Generating {target_count} 2-D physical records for Novelty RMC-PUF...")

    keys = list(hst_db.keys())[:target_count]
    
    # Process in batches for high performance
    chal_bits_list = []
    c_hex_list = []
    b_id_list = []
    
    for k in keys:
        entry = hst_db[k]
        c_bits = entry["challenge_bits"]
        chal_bits_list.append(c_bits)
        c_hex_list.append(entry.get("challenge_hex", k))
        b_id_list.append(entry.get("board_id", "Board_1"))

    chal_matrix = np.array(chal_bits_list, dtype=np.int32)
    t0 = time.time()
    responses, composite_states = model.evaluate_batch(chal_matrix)
    t1 = time.time()
    print(f"[INFO] Evaluated {target_count} CRPs in {t1 - t0:.3f} seconds.")

    ones_count = 0
    for i in range(target_count):
        c_hex = c_hex_list[i]
        c_bits = chal_bits_list[i]
        r_bit = int(responses[i])
        s_comp = int(composite_states[i])
        sx = s_comp & 0x3F
        sy = (s_comp >> 6) & 0x3F
        ones_count += r_bit

        novelty_db[c_hex] = {
            "record_id": i + 1,
            "board_id": b_id_list[i],
            "board_sample_idx": i + 1,
            "session_id": "SIM_PRE_ENROLL_HST_CHAL",
            "challenge_hex": c_hex,
            "challenge_bits": c_bits,
            "challenge_source": "HST_RMC_PUF_Physical_Basys3",
            "response": r_bit,
            "final_state": s_comp,
            "state_x": sx,
            "state_y": sy,
            "terminal_state_12bit": s_comp,
            "quadrant_region": f"Q({1 if sx>=32 else 0},{1 if sy>=32 else 0})",
            "k_rounds": 4,
            "steps_per_round": 32,
            "start_mode": 1,
            "source": "MODEL_SIMULATED_FROM_HST_CHALLENGES",
            "timestamp": time.strftime("%Y-%m-%d %H:%M:%S")
        }

    with open(out_file, "w") as f:
        json.dump(novelty_db, f, indent=2)

    unif = (ones_count / target_count) * 100.0
    print(f"[SUCCESS] Wrote {len(novelty_db)} records to: {out_file}")
    print(f"[METRIC]  2-D Quadrant Uniformity: {unif:.2f}% ({ones_count}/{target_count} ones)")

if __name__ == "__main__":
    main()
