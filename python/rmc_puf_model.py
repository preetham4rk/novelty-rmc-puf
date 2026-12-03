# ============================================================================
# File: python/rmc_puf_model.py
# Project: Basys3 Novelty RMC PUF (novelty_project)
# Description: Vectorized mathematical and behavioral simulation model of the
#              Novelty RMC PUF incorporating all 3 major architectural features:
#              [Novelty 1] Multi-Bit Jump Steps in {-2, -1, +1, +2} mod M
#              [Novelty 2] 2-D Toroidal Grid State Space (Sx, Sy) with
#                          Inter-Round Coordinate Permutation (Sx <-> Sy)
#              [Novelty 3] Configurable Multi-Round Recursive Feedback (K > 2)
#                          with Dynamic Challenge Rotation C_rec(k) = Rotate(Rir, k)
# ============================================================================

import numpy as np

class APUFModel:
    """
    Standard Arbiter PUF Model with N symmetric 2x2 switch stages.
    Process Variations:
      - alpha_i: Common-mode delay difference ~ N(0, sigma_p)
      - beta_i: Differential switch delay variation ~ N(0, sigma_q)
      - noise: Gaussian thermal jitter ~ N(0, sigma_noise)
    """
    def __init__(self, n_stages=64, noise_sigma=0.002, seed=None):
        self.n_stages = n_stages
        self.noise_sigma = noise_sigma
        self.rng = np.random.RandomState(seed)

        # Standard deviations per Table II of Huang et al.
        self.alpha = self.rng.normal(0.0, 0.05, size=n_stages)
        self.beta  = self.rng.normal(0.0, 0.05, size=n_stages)

    def evaluate_stages_batch(self, challenges, add_noise=False):
        challenges = np.atleast_2d(challenges).astype(np.int32)
        m, n = challenges.shape
        c_sign = 1 - 2 * challenges

        delays = np.zeros((m, n), dtype=np.float64)
        cum_delay = np.zeros(m, dtype=np.float64)

        if add_noise and self.noise_sigma > 0:
            noise = self.rng.normal(0.0, self.noise_sigma, size=(m, n))
        else:
            noise = np.zeros((m, n), dtype=np.float64)

        for i in range(n):
            cum_delay = c_sign[:, i] * (cum_delay + self.beta[i]) + self.alpha[i] + noise[:, i]
            delays[:, i] = cum_delay

        rir_batch = (delays > 0).astype(np.int32)
        return rir_batch, delays

    def evaluate_stages(self, challenge, add_noise=False):
        rir, delays = self.evaluate_stages_batch(np.array([challenge]), add_noise=add_noise)
        return rir[0], delays[0]

    def evaluate_response_batch(self, challenges, add_noise=False):
        rir_batch, _ = self.evaluate_stages_batch(challenges, add_noise=add_noise)
        return rir_batch[:, -1]

    def evaluate_response(self, challenge, add_noise=False):
        return self.evaluate_response_batch(np.array([challenge]), add_noise=add_noise)[0]


class NoveltyRMCPUFModel:
    """
    Upgraded Novelty RMC PUF Model integrating:
      1. Multi-Bit Jumps: {-2, -1, +1, +2} mod M driven by 2-bit directive pairs
      2. 2-D Toroidal Grid: (Sx, Sy) in [0, Mx-1] x [0, My-1] (64x64 = 4096 states)
         with inter-round coordinate permutation (Sx <-> Sy) at round boundaries
      3. Multi-Round Execution: K rounds (K > 2, default K=4) with dynamic rotations
         C_rec(k) = RotateLeft(Rir, k)
      4. 2-D Torus Spatial Quantization: R = Sx[MSB] ^ Sy[MSB]
    """
    def __init__(self, n_stages=64, mx=64, my=64, k_rounds=4, steps_per_round=32, start_mode=1, noise_sigma=0.002, seed=None):
        self.n_stages = n_stages
        self.mx = mx
        self.my = my
        self.wx = int(np.ceil(np.log2(mx)))
        self.wy = int(np.ceil(np.log2(my)))
        self.state_width = self.wx + self.wy
        self.k_rounds = k_rounds
        self.steps_per_round = steps_per_round
        self.start_mode = start_mode
        self.apuf = APUFModel(n_stages=n_stages, noise_sigma=noise_sigma, seed=seed)

    @staticmethod
    def _compute_delta(pair_bits):
        """
        Maps 2-bit directive to multi-bit jump (Novelty 1):
          2'b11 -> +2
          2'b10 -> +1
          2'b01 -> -1
          2'b00 -> -2
        """
        # pair_bits in {0, 1, 2, 3}
        delta = np.zeros_like(pair_bits, dtype=np.int32)
        delta[pair_bits == 3] = 2
        delta[pair_bits == 2] = 1
        delta[pair_bits == 1] = -1
        delta[pair_bits == 0] = -2
        return delta

    def evaluate_batch(self, challenges, add_noise=False):
        challenges = np.atleast_2d(challenges).astype(np.int32)
        m, n = challenges.shape

        # Initial Round 0 with external challenges
        rir, _ = self.apuf.evaluate_stages_batch(challenges, add_noise=add_noise)

        # Initial S_start for 2-D state (Sx, Sy) strictly matching RTL START_MODE
        powers_x = (1 << np.arange(self.wx))
        powers_y = (1 << np.arange(self.wy))

        if self.start_mode == 1:
            # Challenge-derived (START_MODE 1 in RTL: challenge_in[WX-1:0], challenge_in[WX+WY-1:WX])
            sx = np.dot(challenges[:, :self.wx], powers_x) % self.mx
            sy = np.dot(challenges[:, self.wx:self.wx + self.wy], powers_y) % self.my
        elif self.start_mode == 2:
            # Fixed zero
            sx = np.zeros(m, dtype=np.int32)
            sy = np.zeros(m, dtype=np.int32)
        else:
            # Rir-derived (START_MODE 0 in RTL: rir[WX-1:0], rir[WX+WY-1:WX])
            sx = np.dot(rir[:, :self.wx], powers_x) % self.mx
            sy = np.dot(rir[:, self.wx:self.wx + self.wy], powers_y) % self.my

        half_n = n // 2

        # Execute K rounds (Novelty 3)
        for r in range(self.k_rounds):
            if r > 0:
                # Coordinate rotation between rounds (Novelty 2)
                sx, sy = sy.copy(), sx.copy()

                # Dynamic challenge rotation: C_rec(r) = RotateLeft(rir, r) (Novelty 3)
                c_rec = np.roll(rir, -r, axis=1)
                rir, _ = self.apuf.evaluate_stages_batch(c_rec, add_noise=add_noise)

            # Split Rir into Bank X and Bank Y
            buf_x = rir[:, :half_n].copy()
            buf_y = rir[:, half_n:].copy()

            # Execute Markov walk for steps_per_round cycles
            for step in range(self.steps_per_round):
                # Extract 2-bit pairs (Novelty 1)
                pair_x = buf_x[:, 0] + 2 * buf_x[:, 1]
                pair_y = buf_y[:, 0] + 2 * buf_y[:, 1]

                dx = self._compute_delta(pair_x)
                dy = self._compute_delta(pair_y)

                sx = (sx + dx) % self.mx
                sy = (sy + dy) % self.my

                # Cyclic 2-bit rotation of buffer
                buf_x = np.roll(buf_x, -2, axis=1)
                buf_y = np.roll(buf_y, -2, axis=1)

        # 2-D Spatial Partitioning Quantization (Equation 18 extended to 2D)
        # R = Sx[MSB] ^ Sy[MSB]
        msb_x = (sx >= (self.mx // 2)).astype(np.int32)
        msb_y = (sy >= (self.my // 2)).astype(np.int32)
        responses = msb_x ^ msb_y

        composite_state = (sy << self.wx) | sx
        return responses, composite_state

    def evaluate(self, challenge, add_noise=False, return_internals=False):
        resp, state = self.evaluate_batch(np.array([challenge]), add_noise=add_noise)
        if return_internals:
            st = int(state[0])
            return {
                "response": int(resp[0]),
                "s_end": st,
                "final_state": st,
                "state_x": st % self.mx,
                "state_y": st // self.mx,
                "rounds": self.k_rounds
            }
        return int(resp[0])


class HSTRMCPUFModel:
    """
    Baseline Recursive Markov Chain PUF (Huang et al., IEEE TVLSI August 2026):
      - 1-D Circular Ring of N states [0, N-1]
      - Single-bit step Markov random walk: Delta S in {-1, +1} mod N
          Rir[t] == 1 -> +1
          Rir[t] == 0 -> -1
      - Fixed K=2 rounds with C_rec = RotateLeft(Rir, 1)
      - 1-D Threshold Quantization: R = 1 if S_end >= N/2 else 0
    """
    def __init__(self, n_stages=64, n_states=64, k_rounds=2, steps_per_round=32, start_mode=1, noise_sigma=0.002, seed=None):
        self.n_stages = n_stages
        self.n_states = n_states
        self.w = int(np.ceil(np.log2(n_states)))
        self.k_rounds = k_rounds
        self.steps_per_round = steps_per_round
        self.start_mode = start_mode
        self.apuf = APUFModel(n_stages=n_stages, noise_sigma=noise_sigma, seed=seed)

    def evaluate_batch(self, challenges, add_noise=False):
        challenges = np.atleast_2d(challenges).astype(np.int32)
        m, n = challenges.shape

        rir, _ = self.apuf.evaluate_stages_batch(challenges, add_noise=add_noise)

        # Initial state on 1-D ring
        powers = (1 << np.arange(self.w))
        if self.start_mode == 1:
            s = np.dot(challenges[:, :self.w], powers) % self.n_states
        elif self.start_mode == 2:
            s = np.zeros(m, dtype=np.int32)
        else:
            s = np.dot(rir[:, :self.w], powers) % self.n_states

        for r in range(self.k_rounds):
            if r > 0:
                # RotateLeft(rir, 1)
                c_rec = np.roll(rir, -1, axis=1)
                rir, _ = self.apuf.evaluate_stages_batch(c_rec, add_noise=add_noise)

            buf = rir.copy()
            for step in range(self.steps_per_round):
                # 1-bit step: 1 -> +1, 0 -> -1
                step_bit = buf[:, 0]
                delta = 2 * step_bit - 1
                s = (s + delta) % self.n_states
                buf = np.roll(buf, -1, axis=1)

        # 1-D Threshold Quantization: R = (s >= N/2)
        responses = (s >= (self.n_states // 2)).astype(np.int32)
        return responses, s

    def evaluate(self, challenge, add_noise=False, return_internals=False):
        resp, state = self.evaluate_batch(np.array([challenge]), add_noise=add_noise)
        if return_internals:
            st = int(state[0])
            return {
                "response": int(resp[0]),
                "s_end": st,
                "final_state": st,
                "rounds": self.k_rounds
            }
        return int(resp[0])


# Compatibility aliases
BaselineRMCPUFModel = HSTRMCPUFModel
RMCPUFModel = NoveltyRMCPUFModel

def generate_random_challenges(num_samples, n_stages=64, seed=None):
    rng = np.random.RandomState(seed)
    return rng.randint(0, 2, size=(num_samples, n_stages), dtype=np.int32)
