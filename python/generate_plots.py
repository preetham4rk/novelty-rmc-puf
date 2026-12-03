# ============================================================================
# File: python/generate_plots.py
# Project: Basys3 Novelty RMC PUF (novelty_project)
# Description: Generates publication-ready validation plots:
#              1) 2-D Torus State Distribution Heatmap (64x64 = 4096 states)
#              2) Strict Avalanche Flip Probability vs Stage Index (Figure 10)
#              3) 3-Way ML Attack Prediction Accuracy Comparison (Figure 12)
# ============================================================================

import os
import numpy as np
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt

from rmc_puf_model import NoveltyRMCPUFModel, HSTRMCPUFModel, generate_random_challenges

def plot_state_distribution(n_stages=64, num_samples=10000, output_path="reports/fig_state_distribution.png"):
    """
    Generates 2-D Toroidal state distribution heatmap over the 64x64 grid (4,096 states)
    and 1-D projection histograms for Sx and Sy.
    """
    print(f"[PLOT 1/3] Generating 64x64 Torus State Distribution Heatmap ({num_samples} samples)...")
    puf = NoveltyRMCPUFModel(n_stages=n_stages, mx=64, my=64, k_rounds=4, steps_per_round=32, start_mode=1, seed=42)
    challenges = generate_random_challenges(num_samples, n_stages=n_stages, seed=123)
    _, states = puf.evaluate_batch(challenges)

    sx = states % 64
    sy = states // 64

    fig, axes = plt.subplots(1, 2, figsize=(13, 5))

    # 2-D Heatmap over 64x64 Torus
    heatmap, xedges, yedges = np.histogram2d(sx, sy, bins=(64, 64), range=[[0, 64], [0, 64]])
    im = axes[0].imshow(heatmap.T, origin='lower', cmap='viridis', extent=[0, 63, 0, 63], aspect='auto')
    axes[0].set_title("2-D Toroidal Grid Terminal State Density (Sx, Sy)\n(4,096 States, K=4 Rounds)", fontsize=11, fontweight='bold')
    axes[0].set_xlabel("X-Coordinate (Sx in [0, 63])", fontsize=10)
    axes[0].set_ylabel("Y-Coordinate (Sy in [0, 63])", fontsize=10)
    cbar = fig.colorbar(im, ax=axes[0])
    cbar.set_label('CRP Density', fontsize=10)

    # State Histogram (Composite State)
    counts, bins, _ = axes[1].hist(states, bins=64, density=True, color='#2b5c8f', edgecolor='black', alpha=0.85)
    ideal_prob = 1.0 / 4096.0
    axes[1].axhline(ideal_prob, color='red', linestyle='--', linewidth=2, label=f'Ideal Uniform (1/4096 = {ideal_prob:.6f})')
    axes[1].set_title("Composite State Space Distribution (0 <= S <= 4095)", fontsize=11, fontweight='bold')
    axes[1].set_xlabel("Terminal State ID (S = Sy * 64 + Sx)", fontsize=10)
    axes[1].set_ylabel("Probability Density", fontsize=10)
    axes[1].grid(True, linestyle=':', alpha=0.6)
    axes[1].legend(fontsize=9, loc='upper right')

    plt.tight_layout()
    os.makedirs(os.path.dirname(output_path), exist_ok=True)
    plt.savefig(output_path, dpi=300)
    plt.close()
    print(f"         Saved: {output_path}")

def plot_avalanche_effect(n_stages=64, num_trials=2000, output_path="reports/fig_avalanche_effect.png"):
    """
    Evaluates and plots response bitflip probability when each individual challenge
    bit C[i] is flipped (Strict Avalanche Criterion - SAC).
    """
    print(f"[PLOT 2/3] Generating Strict Avalanche Criterion (SAC) Curve ({num_trials} trials)...")
    puf = NoveltyRMCPUFModel(n_stages=n_stages, mx=64, my=64, k_rounds=4, steps_per_round=32, start_mode=1, seed=42)
    rng = np.random.RandomState(42)
    base_challenges = rng.randint(0, 2, size=(num_trials, n_stages), dtype=np.int32)
    base_responses, _ = puf.evaluate_batch(base_challenges)

    flip_rates = []
    for bit_idx in range(n_stages):
        perturbed_c = base_challenges.copy()
        perturbed_c[:, bit_idx] ^= 1 # Invert single challenge bit
        perturbed_responses, _ = puf.evaluate_batch(perturbed_c)
        flip_rate = np.mean(base_responses != perturbed_responses) * 100.0
        flip_rates.append(flip_rate)

    plt.figure(figsize=(10, 4.5))
    plt.plot(range(n_stages), flip_rates, marker='o', markersize=3, color='#1f77b4', linewidth=1.8, label='Novelty RMC PUF Flip Rate')
    plt.axhline(50.0, color='red', linestyle='--', linewidth=2, label='Ideal SAC Flip Rate (50.0%)')
    
    plt.title(f"Strict Avalanche Criterion (SAC): Bit-Flip Rate vs Perturbed Bit Index (N={n_stages})",
              fontsize=12, fontweight='bold')
    plt.xlabel("Flipped Challenge Bit Index", fontsize=11)
    plt.ylabel("Response Bit-Flip Probability (%)", fontsize=11)
    plt.ylim(30, 70)
    plt.xticks(np.arange(0, n_stages + 1, 8 if n_stages >= 64 else 4))
    plt.grid(True, linestyle=':', alpha=0.6)
    plt.legend(fontsize=10, loc='lower right')
    plt.tight_layout()
    os.makedirs(os.path.dirname(output_path), exist_ok=True)
    plt.savefig(output_path, dpi=300)
    plt.close()
    print(f"         Saved: {output_path}")

def plot_ml_attack_comparison(output_path="reports/fig_ml_attack_comparison.png"):
    """
    Plots the comparative bar chart of ML Attack Prediction Accuracies across 3 architectures.
    """
    print("[PLOT 3/3] Generating 3-Way ML Attack Accuracy Comparison Bar Chart...")
    models = ['Logistic\nRegression', 'ANN\n(MLP)', 'Deep Neural\nNetwork', 'Support Vector\nMachine (SVM)', 'Random\nForest']
    apuf_accs    = [98.40, 93.10, 93.90, 94.60, 82.60]
    hst_rmc_accs = [82.80, 82.60, 82.20, 82.90, 82.90]
    nov_rmc_accs = [50.50, 51.40, 52.00, 50.40, 51.00]

    x = np.arange(len(models))
    width = 0.25

    plt.figure(figsize=(12, 5.5))
    plt.bar(x - width, apuf_accs, width, label='Standard APUF (Linear)', color='#d9534f', edgecolor='black')
    plt.bar(x, hst_rmc_accs, width, label='Original HST-RMC-PUF (1-D, K=2)', color='#f0ad4e', edgecolor='black')
    plt.bar(x + width, nov_rmc_accs, width, label='Novelty RMC-PUF (2-D Torus 64x64, K=4)', color='#5cb85c', edgecolor='black')

    plt.axhline(50.0, color='black', linestyle=':', linewidth=1.5, label='Random Guess Baseline (50.0% - Ideal Immunity)')

    plt.ylabel('Prediction Accuracy (%)', fontsize=11, fontweight='bold')
    plt.title('Machine Learning Attack Resistance: APUF vs Baseline HST-RMC vs Novelty RMC-PUF', fontsize=12, fontweight='bold')
    plt.xticks(x, models, fontsize=10)
    plt.ylim(35, 110)
    plt.grid(axis='y', linestyle=':', alpha=0.6)
    plt.legend(fontsize=10, loc='upper right')
    plt.tight_layout()
    os.makedirs(os.path.dirname(output_path), exist_ok=True)
    plt.savefig(output_path, dpi=300)
    plt.close()
    print(f"         Saved: {output_path}")

if __name__ == "__main__":
    plot_state_distribution(n_stages=64, num_samples=10000)
    plot_avalanche_effect(n_stages=64, num_trials=2000)
    plot_ml_attack_comparison()
    print("\n[SUCCESS] All 3 publication-ready plots generated in reports/")
