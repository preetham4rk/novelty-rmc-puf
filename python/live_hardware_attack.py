# ============================================================================
# File: python/live_hardware_attack.py
# Project: Novelty RMC PUF on Basys-3 (Artix-7 XC7A35T) - N=64 Category Only
# Description: Live Hardware Attack Evaluation for Novelty RMC PUF:
#              - Evaluates ML attacks on Physical Basys-3 Silicon CRPs
#              - Loads directly from physical Excel workbook (Physical_Live_CRPs)
#              - Evaluates all 10 boards and K=2, 3, 4 with 8k/2k split
#              - EXCLUSIVELY evaluates LR, ANN, DNN, and CMA-ES
# ============================================================================

import sys
import os
import argparse
import warnings
warnings.filterwarnings("ignore")

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
PROJECT_ROOT = os.path.dirname(SCRIPT_DIR)
sys.path.insert(0, SCRIPT_DIR)

from ml_attack_suite import run_rigorous_ml_attacks


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Live / offline ML attacks on Novelty RMC PUF across all 10 boards and K=2, 3, 4")
    parser.add_argument("--n_stages", type=int, default=64, choices=[64], help="Stage count (strictly 64)")
    args = parser.parse_args()

    run_rigorous_ml_attacks()
