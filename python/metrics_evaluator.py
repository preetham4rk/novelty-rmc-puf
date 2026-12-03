# ============================================================================
# File: python/metrics_evaluator.py
# Project: RMC PUF Implementation on Basys-3 (Artix-7)
# Description: Evaluator for Standard PUF Cryptographic Quality Metrics:
#              1) Uniqueness (Inter-chip Hamming Distance, Eq. 19)
#              2) Uniformity (Bit balance / Hamming Weight, Eq. 20)
#              3) Reliability (Intra-chip stability under noise/jitter, Eq. 21)
#              4) Strict Avalanche Criterion (SAC - 1-bit challenge perturbation)
#              5) Markov Chain State Distribution Histogram (Figures 7 & 8)
# ============================================================================

import numpy as np

def evaluate_uniqueness(puf_instances, challenges):
    """
    Computes Inter-Chip Hamming Distance (HD) across multiple isomorphic PUF chips.
    Eq. 19: Uniqueness = (2 / (K * (K - 1) * L)) * sum_{i=1}^{K-1} sum_{j=i+1}^K HD(R_i, R_j) * 100%
    Ideal = 50.0%
    """
    k = len(puf_instances)
    l = len(challenges)
    
    responses = np.zeros((k, l), dtype=np.int32)
    for idx, puf in enumerate(puf_instances):
        resp, _ = puf.evaluate_batch(challenges)
        responses[idx, :] = resp

    total_hd = 0
    comparisons = 0
    for i in range(k):
        for j in range(i + 1, k):
            hd = np.sum(responses[i, :] != responses[j, :])
            total_hd += hd
            comparisons += 1

    avg_uniqueness = (total_hd / (comparisons * l)) * 100.0
    return avg_uniqueness, responses

def evaluate_uniformity(responses_matrix):
    """
    Computes Intra-Chip Uniformity (Hamming Weight balance) across chips.
    Eq. 20: Uniformity = (1 / L) * sum_{l=1}^L R_{i,l} * 100%
    Ideal = 50.0%
    """
    # responses_matrix shape: (K chips, L CRPs)
    uniformities = np.mean(responses_matrix, axis=1) * 100.0
    avg_uniformity = np.mean(uniformities)
    std_uniformity = np.std(uniformities)
    return avg_uniformity, std_uniformity, uniformities

def evaluate_reliability(puf_instance, challenges, num_evals=50, noise_sigma=0.002):
    """
    Computes Intra-Chip Reliability under repeated noisy evaluations.
    Eq. 21: Reliability = 100% - (1 / T) * sum_{t=1}^T (HD(R_ref, R_t) / L) * 100%
    Paper reported: 98.9% - 99.97%
    """
    l = len(challenges)
    # Reference response without thermal jitter
    ref_resp, _ = puf_instance.evaluate_batch(challenges, add_noise=False)

    hd_sum = 0
    for _ in range(num_evals):
        noisy_resp, _ = puf_instance.evaluate_batch(challenges, add_noise=True)
        hd = np.sum(ref_resp != noisy_resp)
        hd_sum += hd

    ber = (hd_sum / (num_evals * l)) * 100.0
    reliability = 100.0 - ber
    return reliability

def evaluate_avalanche_effect(puf_instance, num_trials=2000, n_stages=64):
    """
    Evaluates Strict Avalanche Criterion (SAC) when 1 challenge bit is inverted.
    Measures difference across:
      - Round 1 Intermediate responses (Rir1)
      - Round 2 Recursive Challenge (C_rec)
      - Round 2 Intermediate responses (Rir2)
      - Final Quantized Response Bit (R)
    """
    rng = np.random.RandomState(42)
    c1_batch = rng.randint(0, 2, size=(num_trials, n_stages), dtype=np.int32)
    c2_batch = c1_batch.copy()

    # Flip 1 random bit in each challenge pair
    flip_pos = rng.randint(0, n_stages, size=num_trials)
    for row in range(num_trials):
        c2_batch[row, flip_pos[row]] ^= 1

    r1_a, _ = puf_instance.apuf.evaluate_stages_batch(c1_batch)
    r1_b, _ = puf_instance.apuf.evaluate_stages_batch(c2_batch)
    crec_a = np.roll(r1_a, -1, axis=1)
    crec_b = np.roll(r1_b, -1, axis=1)
    r2_a, _ = puf_instance.apuf.evaluate_stages_batch(crec_a)
    r2_b, _ = puf_instance.apuf.evaluate_stages_batch(crec_b)

    resp_a, _ = puf_instance.evaluate_batch(c1_batch)
    resp_b, _ = puf_instance.evaluate_batch(c2_batch)

    # Calculate overall flip rate and specific SAC flip rate across all bit positions
    bit_flip_rates = []
    for b in range(n_stages):
        cb = c1_batch.copy()
        cb[:, b] ^= 1
        resp_b_pos, _ = puf_instance.evaluate_batch(cb)
        bit_flip_rates.append(np.mean(resp_a != resp_b_pos) * 100.0)

    return {
        "rir1_avg_diff": np.mean(r1_a != r1_b) * 100.0,
        "c_rec_avg_diff": np.mean(crec_a != crec_b) * 100.0,
        "rir2_avg_diff": np.mean(r2_a != r2_b) * 100.0,
        "resp_flip_rate": np.mean(resp_a != resp_b) * 100.0,
        "mean_sac_flip_rate": np.mean(bit_flip_rates)
    }

def evaluate_state_distribution(puf_instance, challenges):
    """
    Calculates the probability distribution of the final state Send
    over the state space [0, N-1] to reproduce Figure 6.
    """
    _, states = puf_instance.evaluate_batch(challenges)
    n = puf_instance.state_space
    counts = np.bincount(states, minlength=n)
    return counts / len(challenges)
