# ============================================================================
# File: python/nist_test_suite.py
# Project: RMC PUF Implementation on Basys-3 (Artix-7)
# Description: NIST SP 800-22 Randomness Statistical Test Suite for PUF Responses.
#              Evaluates:
#              1. Frequency (Monobit) Test
#              2. Frequency Test within a Block (Block Frequency)
#              3. Runs Test
#              4. Cumulative Sums (Forward & Reverse) Test
# ============================================================================

import math
import numpy as np

def erfc(x):
    """Complementary error function using math.erfc"""
    return math.erfc(x)

def monobit_test(bit_sequence):
    """
    NIST SP 800-22 Section 2.1: Frequency (Monobit) Test
    Tests whether the number of 1s and 0s are approximately equal.
    """
    n = len(bit_sequence)
    # Convert bits {0, 1} to {-1.0, +1.0} using float conversion to avoid unsigned underflow
    bits = np.array(bit_sequence, dtype=np.float64)
    s_n = np.sum(2.0 * bits - 1.0)
    s_obs = abs(s_n) / math.sqrt(n)
    p_value = erfc(s_obs / math.sqrt(2))
    passed = p_value >= 0.01
    return {
        "test_name": "Frequency (Monobit) Test",
        "statistic": float(s_obs),
        "p_value": float(p_value),
        "passed": passed
    }

def block_frequency_test(bit_sequence, block_size=128):
    """
    NIST SP 800-22 Section 2.2: Frequency Test within a Block
    Tests whether the frequency of 1s in an M-bit block is approximately M/2.
    """
    n = len(bit_sequence)
    if n < block_size:
        block_size = max(16, n // 4)
    
    num_blocks = n // block_size
    if num_blocks == 0:
        return {"test_name": "Block Frequency Test", "statistic": 0.0, "p_value": 1.0, "passed": True}

    bits = np.array(bit_sequence[:num_blocks * block_size])
    blocks = bits.reshape((num_blocks, block_size))
    proportions = np.mean(blocks, axis=1)
    
    chi_squared = 4.0 * block_size * np.sum((proportions - 0.5) ** 2)
    
    # Incomplete gamma function approximation for chi^2 with num_blocks degrees of freedom
    # Using normal approximation for degrees of freedom >= 30, or standard gammaincc if available
    try:
        from scipy.special import gammaincc
        p_value = gammaincc(num_blocks / 2.0, chi_squared / 2.0)
    except ImportError:
        # Wilson-Hilferty transformation approximation
        dof = num_blocks
        z = ((chi_squared / dof) ** (1/3) - (1 - 2/(9*dof))) / math.sqrt(2/(9*dof))
        p_value = 0.5 * erfc(z / math.sqrt(2))

    passed = p_value >= 0.01
    return {
        "test_name": f"Block Frequency Test (M={block_size})",
        "statistic": float(chi_squared),
        "p_value": float(p_value),
        "passed": passed
    }

def runs_test(bit_sequence):
    """
    NIST SP 800-22 Section 2.3: Runs Test
    Tests whether the number of runs of consecutive 1s and 0s is as expected.
    """
    n = len(bit_sequence)
    pi = np.mean(bit_sequence)
    
    # Pre-test prerequisite: Frequency test must not be egregiously unbalanced
    if abs(pi - 0.5) >= (2.0 / math.sqrt(n)):
        return {
            "test_name": "Runs Test",
            "statistic": 0.0,
            "p_value": 0.0,
            "passed": False,
            "note": "Failed prerequisite frequency threshold"
        }

    # Count runs (transitions where bit[k] != bit[k+1])
    bits = np.array(bit_sequence)
    transitions = np.sum(bits[:-1] != bits[1:])
    v_obs = transitions + 1

    numerator = abs(v_obs - 2.0 * n * pi * (1.0 - pi))
    denominator = 2.0 * math.sqrt(2.0 * n) * pi * (1.0 - pi)
    
    if denominator == 0:
        p_value = 0.0
    else:
        p_value = erfc(numerator / denominator)

    passed = p_value >= 0.01
    return {
        "test_name": "Runs Test",
        "statistic": float(v_obs),
        "p_value": float(p_value),
        "passed": passed
    }

def cumulative_sums_test(bit_sequence, mode="forward"):
    """
    NIST SP 800-22 Section 2.13: Cumulative Sums (Cusum) Test
    Tests maximum excursion of random walk formed by cumulative sum of {-1, +1}.
    """
    n = len(bit_sequence)
    bits = np.array(bit_sequence, dtype=np.float64)
    if mode == "reverse":
        bits = bits[::-1]
    
    # Translate {0, 1} to {-1, +1}
    x = 2.0 * bits - 1.0
    s = np.cumsum(x)
    z = np.max(np.abs(s))
    
    # Standard normal cumulative distribution approximation
    # Summing terms per NIST specification
    sum1 = 0.0
    sum2 = 0.0
    k_start_1 = int(math.floor((-n / z + 1) / 4))
    k_end_1 = int(math.floor((n / z - 1) / 4))
    for k in range(k_start_1, k_end_1 + 1):
        t1 = (4 * k + 1) * z / math.sqrt(n)
        t2 = (4 * k - 1) * z / math.sqrt(n)
        sum1 += 0.5 * erfc(t1 / math.sqrt(2)) - 0.5 * erfc(t2 / math.sqrt(2))

    k_start_2 = int(math.floor((-n / z - 3) / 4))
    k_end_2 = int(math.floor((n / z - 1) / 4))
    for k in range(k_start_2, k_end_2 + 1):
        t1 = (4 * k + 3) * z / math.sqrt(n)
        t2 = (4 * k + 1) * z / math.sqrt(n)
        sum2 += 0.5 * erfc(t1 / math.sqrt(2)) - 0.5 * erfc(t2 / math.sqrt(2))

    p_value = 1.0 - sum1 + sum2
    p_value = max(0.0, min(1.0, p_value))
    passed = p_value >= 0.01
    return {
        "test_name": f"Cumulative Sums ({mode.capitalize()}) Test",
        "statistic": float(z),
        "p_value": float(p_value),
        "passed": passed
    }

def run_nist_suite(bit_sequence):
    """Runs all 4 NIST SP 800-22 tests on a bit stream and returns a summary report."""
    results = []
    results.append(monobit_test(bit_sequence))
    results.append(block_frequency_test(bit_sequence, block_size=128))
    results.append(runs_test(bit_sequence))
    results.append(cumulative_sums_test(bit_sequence, mode="forward"))
    results.append(cumulative_sums_test(bit_sequence, mode="reverse"))
    return results

def print_nist_report(results):
    print("\n" + "=" * 74)
    print("  NIST SP 800-22 STATISTICAL TEST SUITE (PUF RESPONSE STREAM)")
    print("  Significance Level alpha = 0.01 (P-Value >= 0.01 indicates PASS)")
    print("=" * 74)
    print(f"{'Statistical Test Name':<38} | {'P-Value':<10} | {'Test Result':<10}")
    print("-" * 74)
    for res in results:
        status_str = "PASS [OK]" if res["passed"] else "FAIL [X]"
        print(f"{res['test_name']:<38} | {res['p_value']:<10.6f} | {status_str:<10}")
    print("=" * 74 + "\n")
