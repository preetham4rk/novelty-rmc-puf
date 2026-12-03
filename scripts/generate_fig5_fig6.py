import matplotlib.pyplot as plt
import matplotlib.patches as patches
from matplotlib.patches import FancyBboxPatch, FancyArrowPatch
import os

os.makedirs("reports", exist_ok=True)

def make_fig5():
    fig, ax = plt.subplots(figsize=(7.5, 6.8), dpi=300)
    ax.set_xlim(-10, 74)
    ax.set_ylim(-10, 74)
    ax.set_aspect('equal')
    ax.axis('off')

    # Title
    ax.text(32, 71.5, "Fig. 5: 2-D Toroidal Markov State Space (64 × 64 = 4,096 States)",
            ha='center', va='center', fontsize=12, fontweight='bold', color='#1a252f')

    # 4 Quadrants background
    quads = [
        (0, 0, 32, 32, '#eaf2f8', 'Q(0,0): Sx[5]=0, Sy[5]=0\nR = 0 ⊕ 0 = 0'),
        (32, 0, 32, 32, '#fef5e7', 'Q(1,0): Sx[5]=1, Sy[5]=0\nR = 1 ⊕ 0 = 1'),
        (0, 32, 32, 32, '#fef5e7', 'Q(0,1): Sx[5]=0, Sy[5]=1\nR = 0 ⊕ 1 = 1'),
        (32, 32, 32, 32, '#eaf2f8', 'Q(1,1): Sx[5]=1, Sy[5]=1\nR = 1 ⊕ 1 = 0'),
    ]
    for x0, y0, w, h, color, label in quads:
        rect = patches.Rectangle((x0, y0), w, h, linewidth=1.2, edgecolor='#7f8c8d', facecolor=color, zorder=1)
        ax.add_patch(rect)
        ax.text(x0 + w/2, y0 + h - 5.5, label, ha='center', va='top', fontsize=8.5,
                fontweight='bold', color='#2c3e50', zorder=3)

    # Outer border
    border = patches.Rectangle((0, 0), 64, 64, linewidth=2.0, edgecolor='#1f4e78', facecolor='none', zorder=4)
    ax.add_patch(border)

    # Center dashed dividers (at 32)
    ax.plot([32, 32], [0, 64], linestyle='--', linewidth=1.5, color='#2c3e50', zorder=3)
    ax.plot([0, 64], [32, 32], linestyle='--', linewidth=1.5, color='#2c3e50', zorder=3)

    # Axis ticks & labels
    for val in [0, 32, 63]:
        ax.text(val, -2.5, str(val), ha='center', va='top', fontsize=8.5, color='#2c3e50')
        ax.text(-2.2, val, str(val), ha='right', va='center', fontsize=8.5, color='#2c3e50')
    ax.text(32, -6.5, "X-Coordinate: Sx ∈ [0, 63]  (6-bit Register)", ha='center', va='center', fontsize=10, fontweight='bold', color='#1f4e78')
    ax.text(-7.0, 32, "Y-Coordinate: Sy ∈ [0, 63]  (6-bit Register)", ha='center', va='center', rotation=90, fontsize=10, fontweight='bold', color='#1f4e78')

    # Current state node & multi-bit jumps
    sx, sy = 20, 22
    ax.scatter([sx], [sy], s=90, color='#c0392b', zorder=6)
    ax.text(sx + 1.5, sy - 2.5, "State (Sx, Sy)", fontsize=8.5, fontweight='bold', color='#c0392b', zorder=6)

    # Jump arrows (+1, +2, -1, -2)
    jumps = [
        (sx + 8, sy, "+1, +2"),
        (sx - 8, sy, "−1, −2"),
        (sx, sy + 8, "+1, +2"),
        (sx, sy - 8, "−1, −2"),
    ]
    for tx, ty, lbl in jumps:
        arr = FancyArrowPatch((sx, sy), (tx, ty), arrowstyle='->', mutation_scale=12,
                              linewidth=1.8, color='#c0392b', zorder=5)
        ax.add_patch(arr)
        ax.text(tx + (1.0 if tx >= sx else -1.0), ty + (1.2 if ty >= sy else -1.5),
                lbl, ha='center', va='center', fontsize=7.5, fontweight='bold', color='#922b21', zorder=6)

    # Toroidal wrap-around arrows
    wrap_x = FancyArrowPatch((64.5, 16), (64.5, 48), connectionstyle="arc3,rad=0.25",
                             arrowstyle='<->', mutation_scale=12, linewidth=1.6, color='#117864', zorder=5)
    ax.add_patch(wrap_x)
    ax.text(69.5, 32, "mod 64\nWrap", ha='center', va='center', fontsize=8, fontweight='bold', color='#117864')

    wrap_y = FancyArrowPatch((16, 64.5), (48, 64.5), connectionstyle="arc3,rad=-0.2",
                             arrowstyle='<->', mutation_scale=12, linewidth=1.6, color='#117864', zorder=5)
    ax.add_patch(wrap_y)
    ax.text(32, 68.0, "mod 64 Toroidal Wrap-Around", ha='center', va='center', fontsize=8.5, fontweight='bold', color='#117864')

    # Quantizer & Swap badge
    ax.text(48, 12, "Inter-Round Swap:\n(Sx, Sy) → (Sy, Sx)\n\nQuantizer:\nR = Sx[5] ⊕ Sy[5]",
            ha='center', va='center', fontsize=8.5, fontweight='bold', color='#1a252f',
            bbox=dict(boxstyle='round,pad=0.5', facecolor='#ffffff', edgecolor='#1f4e78', linewidth=1.2), zorder=6)

    plt.tight_layout()
    plt.savefig("reports/fig_5_2d_torus.png", dpi=300, bbox_inches='tight', facecolor='white')
    plt.close()

def draw_box(ax, x, y, w, h, title, subtitle="", fc="#eaf2f8", ec="#1f4e78"):
    box = FancyBboxPatch((x, y), w, h, boxstyle="round,pad=0.3,rounding_size=1.0",
                         facecolor=fc, edgecolor=ec, linewidth=1.6, zorder=3)
    ax.add_patch(box)
    if subtitle:
        ax.text(x + w/2, y + h*0.64, title, ha='center', va='center', fontsize=9, fontweight='bold', color='#1a252f', zorder=4)
        ax.text(x + w/2, y + h*0.30, subtitle, ha='center', va='center', fontsize=7.5, color='#2c3e50', zorder=4)
    else:
        ax.text(x + w/2, y + h/2, title, ha='center', va='center', fontsize=9, fontweight='bold', color='#1a252f', zorder=4)

def draw_arrow(ax, p1, p2, label="", lx=0, ly=0, color="#2c3e50"):
    arr = FancyArrowPatch(p1, p2, arrowstyle='->', mutation_scale=13, linewidth=1.6, color=color, zorder=5)
    ax.add_patch(arr)
    if label:
        mx, my = (p1[0] + p2[0])/2 + lx, (p1[1] + p2[1])/2 + ly
        ax.text(mx, my, label, ha='center', va='center', fontsize=7.5, fontweight='bold', color=color, zorder=6)

def make_fig6():
    fig, ax = plt.subplots(figsize=(10, 6.2), dpi=300)
    ax.set_xlim(0, 100)
    ax.set_ylim(0, 62)
    ax.axis('off')

    ax.text(50, 59.5, "Fig. 6: Proposed Novelty 2-D Toroidal Multi-Jump RMC-PUF Architecture",
            ha='center', va='center', fontsize=12.5, fontweight='bold', color='#1a252f')

    # Blocks
    draw_box(ax, 3, 44, 18, 8, "Challenge_in [63:0]", "External 64-bit Input", fc="#f4f6f7", ec="#566573")
    draw_box(ax, 27, 44, 14, 8, "2-to-1 MUX", "Round 1 vs Feedback", fc="#fef5e7", ec="#b9770e")
    draw_box(ax, 48, 42, 22, 11, "64-Stage APUF Core", "Distributed Arbiters\nOutputs R_ir [63:0]", fc="#eaf2f8", ec="#1f4e78")

    draw_box(ax, 27, 24, 30, 11, "2-D Dual-Axis Shift Buffer",
             "Bank X: R_ir[31:0]  |  Bank Y: R_ir[63:32]\nC(k) = RotateLeft(R_ir, k)", fc="#e8f8f5", ec="#117864")

    draw_box(ax, 65, 22, 31, 14, "2-D Toroidal Counter (64×64)",
             "Multi-Jump: ΔS ∈ {−2, −1, +1, +2} mod 64\nInter-Round Swap: Sx ↔ Sy", fc="#fdedec", ec="#c0392b")

    draw_box(ax, 72, 43, 24, 9, "XOR Quantizer", "R = Sx[5] ⊕ Sy[5]  →  1-bit Output", fc="#f5eef8", ec="#7d3c98")

    draw_box(ax, 15, 4, 70, 10, "Configurable Multi-Round FSM Controller  (K ∈ {2, 3, 4} via sw[1:0])",
             "Controls: MUX Select, Shift Enable, 32 Steps/Round (64 / 96 / 128 Total Steps), Coordinate Swap",
             fc="#f4f6f7", ec="#2c3e50")

    # Arrows
    draw_arrow(ax, (21, 48), (27, 48), "C", ly=1.8)
    draw_arrow(ax, (41, 48), (48, 48), "C_active", ly=1.8)
    draw_arrow(ax, (59, 42), (50, 35), "R_ir [63:0]", lx=6.5, ly=0.5)
    draw_arrow(ax, (27, 30), (34, 44), "C(k)", lx=-3.5, ly=0, color="#117864")
    draw_arrow(ax, (57, 29), (65, 29), "pair_x,\npair_y", ly=3.2, color="#c0392b")
    draw_arrow(ax, (84, 36), (84, 43), "{Sy, Sx}", lx=4.5, color="#7d3c98")

    # FSM control arrows
    draw_arrow(ax, (34, 14), (34, 24), "shift_en", lx=-5.0, color="#566573")
    draw_arrow(ax, (75, 14), (75, 22), "step_en,\nswap", lx=5.5, color="#566573")

    plt.tight_layout()
    plt.savefig("reports/fig_6_novelty_architecture.png", dpi=300, bbox_inches='tight', facecolor='white')
    plt.close()

make_fig5()
make_fig6()
print("Saved reports/fig_5_2d_torus.png and reports/fig_6_novelty_architecture.png")
