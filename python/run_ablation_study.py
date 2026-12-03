# ============================================================================
# File: python/run_ablation_study.py
# Project: Basys3 Novelty RMC PUF (novelty_project)
# Description: Formal Ablation Study comparing the baseline HST-RMC-PUF against
#              each individual architectural novelty and the complete architecture.
#              Configurations:
#                1. Baseline HST-RMC (1-D Ring, 1-bit jump, K=2, 1-D threshold)
#                2. Novelty 1 Alone  (1-D Ring, Multi-bit jumps, K=2, 1-D threshold)
#                3. Novelty 2 Alone  (2-D Torus 64x64, 1-bit jump, K=2, Quadrant XOR)
#                4. Novelty 3 Alone  (1-D Ring, 1-bit jump, K=4, 1-D threshold)
#                5. Full Proposed    (2-D Torus, Multi-bit jumps, K=4, Coord Swap)
# ============================================================================

import sys
import os
import time
import numpy as np
import openpyxl
from openpyxl.styles import Font, PatternFill, Alignment, Border, Side
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
from sklearn.linear_model import LogisticRegression
from sklearn.neural_network import MLPClassifier
from sklearn.svm import SVC
from sklearn.model_selection import train_test_split

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
PROJECT_ROOT = os.path.dirname(SCRIPT_DIR)
sys.path.insert(0, SCRIPT_DIR)

from rmc_puf_model import APUFModel, generate_random_challenges

class AblationEvaluator:
    def __init__(self, n_stages=64, num_samples=5000, seed=42):
        self.n_stages = n_stages
        self.num_samples = num_samples
        self.seed = seed
        self.apuf_base = APUFModel(n_stages=n_stages, seed=seed)
        self.apuf_chip2 = APUFModel(n_stages=n_stages, seed=seed + 100)
        self.challenges = generate_random_challenges(num_samples, n_stages=n_stages, seed=seed)

    def eval_baseline(self, apuf, challenges):
        """Config 1: Baseline HST-RMC (1-D Ring, 1-bit, K=2, S>=32)"""
        m = len(challenges)
        rir, _ = apuf.evaluate_stages_batch(challenges)
        s = np.zeros(m, dtype=np.int32)
        for r in range(2):
            if r > 0:
                c_rec = np.roll(rir, -1, axis=1)
                rir, _ = apuf.evaluate_stages_batch(c_rec)
            buf = rir.copy()
            for _ in range(32):
                step_bit = buf[:, 0]
                delta = 2 * step_bit - 1
                s = (s + delta) % 64
                buf = np.roll(buf, -1, axis=1)
        resp = (s >= 32).astype(np.int32)
        return resp, s

    def eval_novelty1_only(self, apuf, challenges):
        """Config 2: Novelty 1 Alone (1-D Ring, Multi-Bit Jumps {-2,-1,+1,+2}, K=2, S>=32)"""
        m = len(challenges)
        rir, _ = apuf.evaluate_stages_batch(challenges)
        s = np.zeros(m, dtype=np.int32)
        half_n = self.n_stages // 2
        for r in range(2):
            if r > 0:
                c_rec = np.roll(rir, -1, axis=1)
                rir, _ = apuf.evaluate_stages_batch(c_rec)
            buf = rir[:, :half_n].copy()
            for _ in range(32):
                pair = buf[:, 0] + 2 * buf[:, 1]
                delta = np.zeros(m, dtype=np.int32)
                delta[pair == 3] = 2
                delta[pair == 2] = 1
                delta[pair == 1] = -1
                delta[pair == 0] = -2
                s = (s + delta) % 64
                buf = np.roll(buf, -2, axis=1)
        resp = (s >= 32).astype(np.int32)
        return resp, s

    def eval_novelty2_only(self, apuf, challenges):
        """Config 3: Novelty 2 Alone (2-D Torus 64x64, 1-bit jumps, K=2, Quadrant XOR)"""
        m = len(challenges)
        rir, _ = apuf.evaluate_stages_batch(challenges)
        powers_x = (1 << np.arange(6))
        powers_y = (1 << np.arange(6))
        sx = np.dot(challenges[:, :6], powers_x) % 64
        sy = np.dot(challenges[:, 6:12], powers_y) % 64
        half_n = self.n_stages // 2
        for r in range(2):
            if r > 0:
                c_rec = np.roll(rir, -1, axis=1)
                rir, _ = apuf.evaluate_stages_batch(c_rec)
            buf_x = rir[:, :half_n].copy()
            buf_y = rir[:, half_n:].copy()
            for _ in range(32):
                dx = 2 * buf_x[:, 0] - 1
                dy = 2 * buf_y[:, 0] - 1
                sx = (sx + dx) % 64
                sy = (sy + dy) % 64
                buf_x = np.roll(buf_x, -1, axis=1)
                buf_y = np.roll(buf_y, -1, axis=1)
        resp = ((sx >= 32).astype(np.int32)) ^ ((sy >= 32).astype(np.int32))
        return resp, (sy << 6) | sx

    def eval_novelty3_only(self, apuf, challenges):
        """Config 4: Novelty 3 Alone (1-D Ring, 1-bit jump, K=4 rounds with dynamic shift)"""
        m = len(challenges)
        rir, _ = apuf.evaluate_stages_batch(challenges)
        s = np.zeros(m, dtype=np.int32)
        for r in range(4):
            if r > 0:
                c_rec = np.roll(rir, -r, axis=1)
                rir, _ = apuf.evaluate_stages_batch(c_rec)
            buf = rir.copy()
            for _ in range(32):
                step_bit = buf[:, 0]
                delta = 2 * step_bit - 1
                s = (s + delta) % 64
                buf = np.roll(buf, -1, axis=1)
        resp = (s >= 32).astype(np.int32)
        return resp, s

    def eval_full_novelty(self, apuf, challenges):
        """Config 5: Full Proposed Architecture (2-D Torus, Multi-Bit Jumps, K=4, Coord Swap)"""
        m = len(challenges)
        rir, _ = apuf.evaluate_stages_batch(challenges)
        powers_x = (1 << np.arange(6))
        powers_y = (1 << np.arange(6))
        sx = np.dot(challenges[:, :6], powers_x) % 64
        sy = np.dot(challenges[:, 6:12], powers_y) % 64
        half_n = self.n_stages // 2
        for r in range(4):
            if r > 0:
                sx, sy = sy.copy(), sx.copy()
                c_rec = np.roll(rir, -r, axis=1)
                rir, _ = apuf.evaluate_stages_batch(c_rec)
            buf_x = rir[:, :half_n].copy()
            buf_y = rir[:, half_n:].copy()
            for _ in range(32):
                pair_x = buf_x[:, 0] + 2 * buf_x[:, 1]
                pair_y = buf_y[:, 0] + 2 * buf_y[:, 1]
                dx = np.zeros(m, dtype=np.int32)
                dx[pair_x == 3] = 2; dx[pair_x == 2] = 1; dx[pair_x == 1] = -1; dx[pair_x == 0] = -2
                dy = np.zeros(m, dtype=np.int32)
                dy[pair_y == 3] = 2; dy[pair_y == 2] = 1; dy[pair_y == 1] = -1; dy[pair_y == 0] = -2
                sx = (sx + dx) % 64
                sy = (sy + dy) % 64
                buf_x = np.roll(buf_x, -2, axis=1)
                buf_y = np.roll(buf_y, -2, axis=1)
        resp = ((sx >= 32).astype(np.int32)) ^ ((sy >= 32).astype(np.int32))
        return resp, (sy << 6) | sx

    def compute_sac(self, eval_func):
        """Computes Strict Avalanche Criterion (SAC) flip probability."""
        r1, _ = eval_func(self.apuf_base, self.challenges[:1000])
        flipped_chals = self.challenges[:1000].copy()
        flipped_chals[:, 0] ^= 1
        r2, _ = eval_func(self.apuf_base, flipped_chals)
        return np.mean(r1 != r2) * 100.0

    def compute_ml_accuracy(self, responses):
        """Evaluates ML modeling attack accuracy using Logistic Regression and ANN."""
        X_train, X_test, y_train, y_test = train_test_split(self.challenges, responses, test_size=0.2, random_state=42)
        lr = LogisticRegression(max_iter=500, random_state=42)
        lr.fit(X_train, y_train)
        acc_lr = lr.score(X_test, y_test) * 100.0

        ann = MLPClassifier(hidden_layer_sizes=(64, 32), max_iter=200, random_state=42)
        ann.fit(X_train, y_train)
        acc_ann = ann.score(X_test, y_test) * 100.0

        return acc_lr, acc_ann

    def run_all(self):
        print("=" * 80)
        print("   COMPREHENSIVE ARCHITECTURAL ABLATION STUDY (N=64)")
        print("=" * 80)

        configs = [
            ("Baseline HST-RMC", self.eval_baseline, "64 (1-D Ring)", "1-bit (+/-1)", 2, "Threshold S>=32"),
            ("Novelty 1 Alone", self.eval_novelty1_only, "64 (1-D Ring)", "Multi-bit (+/-1,2)", 2, "Threshold S>=32"),
            ("Novelty 2 Alone", self.eval_novelty2_only, "4,096 (64x64 Torus)", "1-bit (+/-1)", 2, "Quadrant XOR"),
            ("Novelty 3 Alone", self.eval_novelty3_only, "64 (1-D Ring)", "1-bit (+/-1)", 4, "Threshold S>=32"),
            ("Full Novelty (Proposed)", self.eval_full_novelty, "4,096 (64x64 Torus)", "Multi-bit (+/-1,2)", 4, "Quadrant XOR + Swap")
        ]

        study_data = []

        for name, func, states, jumps, rounds, quant in configs:
            t0 = time.time()
            resp1, states1 = func(self.apuf_base, self.challenges)
            resp2, _ = func(self.apuf_chip2, self.challenges)
            t_eval = time.time() - t0

            unif = np.mean(resp1) * 100.0
            uniq = np.mean(resp1 != resp2) * 100.0
            sac = self.compute_sac(func)
            acc_lr, acc_ann = self.compute_ml_accuracy(resp1)

            print(f"[{name.upper()}]")
            print(f"  States: {states} | Jumps: {jumps} | Rounds: {rounds} | Quant: {quant}")
            print(f"  Uniformity: {unif:5.2f}% | Uniqueness: {uniq:5.2f}% | SAC: {sac:5.2f}%")
            print(f"  ML Attack Accuracy -> LR: {acc_lr:5.2f}% | ANN: {acc_ann:5.2f}%\n")

            study_data.append({
                "Config_Name": name,
                "State_Space": states,
                "Markov_Jumps": jumps,
                "Rounds_K": rounds,
                "Quantization": quant,
                "Uniformity": unif,
                "Uniqueness": uniq,
                "SAC": sac,
                "ML_LR_Acc": acc_lr,
                "ML_ANN_Acc": acc_ann
            })

        self.export_reports(study_data)
        self.plot_ablation_figures(study_data)

    def export_reports(self, data):
        xlsx_path = os.path.join(PROJECT_ROOT, "reports", "Ablation_Study_Report.xlsx")
        wb = openpyxl.Workbook()
        ws = wb.active
        ws.title = "Ablation_Matrix"

        h_fill = PatternFill(start_color="1F497D", end_color="1F497D", fill_type="solid")
        h_font = Font(name="Calibri", size=11, bold=True, color="FFFFFF")
        h_align = Alignment(horizontal="center", vertical="center")
        h_border = Border(left=Side(style="thin", color="D9D9D9"), right=Side(style="thin", color="D9D9D9"), top=Side(style="thin", color="D9D9D9"), bottom=Side(style="thin", color="D9D9D9"))

        headers = [
            "Configuration", "State Space", "Markov Jump Kernel", "Rounds (K)", "Quantization Scheme",
            "Uniformity (%)", "Uniqueness (%)", "SAC (%)", "Logistic Regression (%)", "Neural Net ANN (%)",
            "Security Status"
        ]
        ws.append(headers)
        for col_idx in range(1, len(headers) + 1):
            c = ws.cell(row=1, column=col_idx)
            c.fill = h_fill
            c.font = h_font
            c.alignment = h_align
            c.border = h_border

        for row in data:
            sec_status = "IMMUNE (Random Guess)" if row["ML_ANN_Acc"] <= 53.0 else "VULNERABLE (>80%)"
            ws.append([
                row["Config_Name"],
                row["State_Space"],
                row["Markov_Jumps"],
                row["Rounds_K"],
                row["Quantization"],
                f"{row['Uniformity']:.2f}%",
                f"{row['Uniqueness']:.2f}%",
                f"{row['SAC']:.2f}%",
                f"{row['ML_LR_Acc']:.2f}%",
                f"{row['ML_ANN_Acc']:.2f}%",
                sec_status
            ])

        for col in ws.columns:
            max_len = max(len(str(cell.value or '')) for cell in col)
            col_letter = openpyxl.utils.get_column_letter(col[0].column)
            ws.column_dimensions[col_letter].width = max(max_len + 3, 14)

        wb.save(xlsx_path)
        print(f"[EXCEL OK] Ablation study matrix saved to: {xlsx_path}")

    def plot_ablation_figures(self, data):
        fig_path = os.path.join(PROJECT_ROOT, "reports", "fig_ablation_study.png")
        names = [d["Config_Name"].replace(" (Proposed)", "").replace(" Alone", "") for d in data]
        unif = [d["Uniformity"] for d in data]
        uniq = [d["Uniqueness"] for d in data]
        sac  = [d["SAC"] for d in data]
        ann_acc = [d["ML_ANN_Acc"] for d in data]

        x = np.arange(len(names))
        width = 0.2

        fig, (ax1, ax2) = plt.subplots(1, 2, figsize=(14, 5.5), dpi=300)

        # Plot 1: Security & Statistical Quality Metrics
        rects1 = ax1.bar(x - width, unif, width, label='Uniformity (%)', color='#2B579A')
        rects2 = ax1.bar(x, uniq, width, label='Uniqueness (%)', color='#00A4EF')
        rects3 = ax1.bar(x + width, sac, width, label='SAC (%)', color='#7FBA00')
        ax1.axhline(50.0, color='red', linestyle='--', linewidth=1.2, label='Ideal Target (50%)')
        ax1.set_ylabel('Percentage (%)', fontsize=11, fontweight='bold')
        ax1.set_title('(a) PUF Quality Metrics across Ablation Configurations', fontsize=12, fontweight='bold')
        ax1.set_xticks(x)
        ax1.set_xticklabels(names, rotation=18, ha='right', fontsize=9.5)
        ax1.set_ylim(0, 65)
        ax1.legend(loc='upper right', frameon=True)
        ax1.grid(axis='y', linestyle=':', alpha=0.6)

        # Plot 2: ML Attack Vulnerability vs Resilience
        colors = ['#E81123', '#F25022', '#FFB900', '#737373', '#107C41']
        rects_ml = ax2.bar(names, ann_acc, width=0.55, color=colors, edgecolor='black', linewidth=0.8)
        ax2.axhline(50.0, color='blue', linestyle='--', linewidth=1.2, label='Random Guess Baseline (50%)')
        ax2.set_ylabel('ANN Modeling Attack Accuracy (%)', fontsize=11, fontweight='bold')
        ax2.set_title('(b) Machine Learning Modeling Attack Resilience', fontsize=12, fontweight='bold')
        ax2.set_xticklabels(names, rotation=18, ha='right', fontsize=9.5)
        ax2.set_ylim(40, 95)
        ax2.legend(loc='upper right', frameon=True)
        ax2.grid(axis='y', linestyle=':', alpha=0.6)

        for rect in rects_ml:
            height = rect.get_height()
            ax2.annotate(f'{height:.1f}%',
                         xy=(rect.get_x() + rect.get_width() / 2, height),
                         xytext=(0, 3), textcoords="offset points",
                         ha='center', va='bottom', fontsize=9, fontweight='bold')

        plt.tight_layout()
        plt.savefig(fig_path, dpi=300)
        plt.close()
        print(f"[PLOT OK] Ablation comparison figure saved to: {fig_path}")

if __name__ == "__main__":
    evaluator = AblationEvaluator(n_stages=64, num_samples=5000, seed=42)
    evaluator.run_all()
