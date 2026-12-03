# ============================================================================
# File: python/hardware_uart_client.py
# Project: RMC PUF Implementation on Basys-3 (Artix-7)
# Description: Host PC Python UART Client for Physical Basys-3 Hardware.
#              Communicates via USB-UART bridge at 115200 baud.
#              - Auto-detects Digilent / FTDI / CP2102 COM ports
#              - Pings hardware to verify identity
#              - Sends 64-bit challenge and captures physical response bit
#              - Saves physical CRPs to CSV file with timestamp and details
#              - Does NOT silently fallback to mock mode unless --mock is set!
# ============================================================================

import sys
import os
import time
import argparse
import csv
from datetime import datetime
import numpy as np

try:
    import serial
    import serial.tools.list_ports
    HAS_SERIAL = True
except ImportError:
    HAS_SERIAL = False

from rmc_puf_model import RMCPUFModel

class HardwareNotFoundError(Exception):
    """Raised when physical hardware is requested but not connected."""
    pass

class Basys3RMCPUFClient:
    def __init__(self, port=None, baudrate=115200, timeout=1.0, mock_mode=False, n_stages=64):
        self.n_stages = n_stages
        self.baudrate = baudrate
        self.timeout = timeout
        self.mock_mode = mock_mode
        self.ser = None
        self.port = port
        
        if mock_mode:
            print(f"[MODE] Operating in SIMULATED HARDWARE MODE (--mock flag enabled) for N={self.n_stages} stages.")
            self.mock_puf = RMCPUFModel(n_stages=self.n_stages, seed=42)
        else:
            if not HAS_SERIAL:
                raise ImportError(
                    "[ERROR] pyserial is not installed! Run: python -m pip install pyserial\n"
                    "        To run without hardware for algorithm simulation, pass: --mock"
                )
            
            if self.port is None:
                self.port = self.auto_detect_port()

            if self.port is None:
                raise HardwareNotFoundError(
                    "\n[HARDWARE ERROR] No Basys-3 FPGA board detected on any USB/COM port!\n"
                    "  1. Ensure the Basys-3 micro-USB cable is securely connected to your PC.\n"
                    "  2. Verify the board power switch is turned ON.\n"
                    "  3. Ensure the bitstream ('bitstream/Basys3_Novelty_PUF.bit') is programmed into the FPGA.\n"
                    "  4. If testing without physical hardware, explicitly run with: --mock\n"
                )

            try:
                self.ser = serial.Serial(self.port, self.baudrate, timeout=self.timeout)
                time.sleep(0.1) # Wait for FTDI DTR/RTS stabilization
                print(f"[SUCCESS] Connected to Basys-3 on port {self.port} @ {self.baudrate} baud.")
            except Exception as e:
                raise RuntimeError(
                    f"\n[PORT ERROR] Could not open COM port {self.port}: {e}\n"
                    "  Ensure no other application (e.g. Vivado Hardware Manager or serial terminal) is locking the port.\n"
                )

        # Setup persistent UART transaction logging
        log_dir = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "reports", "physical")
        os.makedirs(log_dir, exist_ok=True)
        self.uart_log_path = os.path.join(log_dir, "uart_live_capture.log")

    @property
    def is_connected(self):
        """Returns True if connected to real physical hardware or in mock mode."""
        if self.mock_mode:
            return True
        return self.ser is not None and hasattr(self.ser, "is_open") and self.ser.is_open

    def auto_detect_port(self):
        """Scans system COM ports for FTDI / Digilent USB devices"""
        if not HAS_SERIAL:
            return None
        ports = serial.tools.list_ports.comports()
        for p in ports:
            desc = p.description.lower()
            hwid = p.hwid.lower()
            if "ftdi" in desc or "digilent" in desc or "usb serial" in desc or "0403" in hwid:
                print(f"[INFO] Auto-detected candidate Basys-3 board on: {p.device} ({p.description})")
                return p.device
        if len(ports) > 0:
            print(f"[INFO] Found COM port: {ports[0].device} ({ports[0].description})")
            return ports[0].device
        return None

    def _log_uart(self, tx_bytes, rx_bytes, info_str=""):
        """Appends raw UART byte frames and decoded telemetry to persistent log."""
        try:
            with open(self.uart_log_path, "a") as f:
                ts = datetime.now().strftime("%Y-%m-%d %H:%M:%S.%f")[:-3]
                tx_hex = " ".join(f"{b:02X}" for b in tx_bytes) if tx_bytes else "EMPTY"
                rx_hex = " ".join(f"{b:02X}" for b in rx_bytes) if rx_bytes else "TIMEOUT/NONE"
                f.write(f"[{ts}] TX ({len(tx_bytes)}B): {tx_hex} | RX ({len(rx_bytes)}B): {rx_hex} | {info_str}\n")
        except Exception:
            pass

    def ping(self):
        """Pings FPGA hardware to verify Novelty RMC PUF identity (6-byte reply: 0x55 0x02 'N' 'P' '2' 0xAA)"""
        if self.mock_mode:
            mock_echo = bytes([0x55, 0x02, 0x4E, 0x50, 0x32, 0xAA])
            self._log_uart(bytes([0xAA, 0x02]), mock_echo, "PING ECHO (NP2 MOCK MODE)")
            return "Novelty-RMC-PUF [NP2] (SOFTWARE MOCK)"
        # Protocol: Host sends 0xAA 0x02 -> Hardware replies 0x55 0x02 'N' 'P' '2' 0xAA (6 bytes)
        self.ser.reset_input_buffer()
        tx_data = bytes([0xAA, 0x02])
        self.ser.write(tx_data)
        resp = self.ser.read(6)
        self._log_uart(tx_data, resp, "PING ECHO COMMAND")
        if len(resp) == 6 and resp[0] == 0x55 and resp[1] == 0x02 and resp[5] == 0xAA:
            board_id = resp[2:5].decode('latin1', errors='ignore')
            return f"Novelty-RMC-PUF [{board_id}]"
        elif len(resp) >= 5 and resp[0] == 0x55 and resp[1] == 0x02:
            board_id = resp[2:5].decode('latin1', errors='ignore')
            return f"Novelty-RMC-PUF [{board_id}]"
        return None

    def set_rounds(self, k_rounds):
        """
        Sends UART command 0x04 to dynamically configure recursive rounds on the FPGA (K=2, 3, or 4).
        Packet: 0xAA 0x04 [k_byte] -> Reply: 0x55 0x04 [echo_bits] 0xAA
        """
        if self.mock_mode:
            print(f"[MODE] Mock PUF rounds set to K={k_rounds}.")
            return True

        if not self.is_connected:
            return False

        k_val = int(k_rounds)
        tx_data = bytes([0xAA, 0x04, k_val])
        self.ser.reset_input_buffer()
        self.ser.write(tx_data)
        resp = self.ser.read(4)
        self._log_uart(tx_data, resp, f"SET ROUNDS K={k_val}")
        if len(resp) == 4 and resp[0] == 0x55 and resp[1] == 0x04 and resp[3] == 0xAA:
            return True
        return False

    def evaluate_challenge(self, challenge_bits):
        """
        Sends N-bit challenge to hardware and receives 1-bit response and Send state.
        challenge_bits: N-element array of 0s and 1s, or int.
        """
        if isinstance(challenge_bits, (int, np.integer)):
            chal_int = int(challenge_bits)
            c_array = np.array([(chal_int >> (self.n_stages - 1 - i)) & 1 for i in range(self.n_stages)], dtype=np.int32)
        else:
            c_array = np.array(challenge_bits, dtype=np.int32)
            chal_int = 0
            for b in c_array:
                chal_int = (chal_int << 1) | int(b)

        if self.mock_mode:
            info = self.mock_puf.evaluate(c_array, return_internals=True)
            num_bytes = self.n_stages // 8
            hex_len = num_bytes * 2
            return {
                "challenge_hex": f"0x{chal_int:0{hex_len}X}",
                "response": info["response"],
                "final_state": info["s_end"],
                "status": "OK (MOCK)"
            }

        # Pack N-bit challenge into bytes (MSB first)
        num_bytes = self.n_stages // 8
        state_mask = self.n_stages - 1
        hex_len = num_bytes * 2

        chal_bytes = [((chal_int >> (8 * (num_bytes - 1 - i))) & 0xFF) for i in range(num_bytes)]
        packet = bytes([0xAA, 0x01] + chal_bytes)
        
        self.ser.reset_input_buffer()
        self.ser.write(packet)
        
        # Expected reply: 0x55 0x01 [resp_byte] [state_low] [state_high] 0xAA (6 bytes)
        raw_reply = self.ser.read(6)
        if len(raw_reply) == 6 and raw_reply[0] == 0x55 and raw_reply[1] == 0x01 and raw_reply[5] == 0xAA:
            resp_bit = raw_reply[2] & 0x01
            final_state = raw_reply[3] | ((raw_reply[4] & 0x0F) << 8) # 12-bit state (0 to 4095)
            sx = final_state & 0x3F
            sy = (final_state >> 6) & 0x3F
            self._log_uart(packet, raw_reply, f"CHAL 0x{chal_int:0{hex_len}X} -> Resp={resp_bit}, State={final_state} (Sx={sx}, Sy={sy})")
            return {
                "challenge_hex": f"0x{chal_int:0{hex_len}X}",
                "response": resp_bit,
                "final_state": final_state,
                "status": "OK (HARDWARE)"
            }
        elif len(raw_reply) >= 5 and raw_reply[0] == 0x55 and raw_reply[1] == 0x01 and raw_reply[4] == 0xAA:
            resp_bit = raw_reply[2] & 0x01
            final_state = raw_reply[3] & 0xFF
            self._log_uart(packet, raw_reply, f"CHAL 0x{chal_int:0{hex_len}X} -> Resp={resp_bit}, State={final_state}")
            return {
                "challenge_hex": f"0x{chal_int:0{hex_len}X}",
                "response": resp_bit,
                "final_state": final_state,
                "status": "OK (HARDWARE)"
            }
        else:
            self._log_uart(packet, raw_reply, "ERROR: INVALID PACKET / TIMEOUT")
            raise RuntimeError(f"Invalid hardware response packet: {raw_reply.hex() if raw_reply else 'TIMEOUT'}")

    def collect_dataset(self, challenges, csv_filename=None):
        """
        Collects responses for an array of challenges.
        Optionally saves CRPs to a CSV file.
        """
        responses = []
        states = []
        crp_rows = []
        total = len(challenges)
        mode_str = "Simulated Software Mock" if self.mock_mode else "Physical Basys-3 Silicon"
        print(f"[INFO] Collecting {total} CRPs from {mode_str}...")
        
        start_time = time.time()
        for idx, chal in enumerate(challenges):
            res = self.evaluate_challenge(chal)
            responses.append(res["response"])
            states.append(res["final_state"])
            crp_rows.append({
                "Index": idx + 1,
                "Challenge_Hex": res["challenge_hex"],
                "Response_Bit": res["response"],
                "Send_State": res["final_state"],
                "Mode": "MOCK" if self.mock_mode else "SILICON"
            })
            if (idx + 1) % 500 == 0 or (idx + 1) == total:
                elapsed = time.time() - start_time
                rate = (idx + 1) / (elapsed + 1e-6)
                print(f"       Progress: {idx + 1}/{total} CRPs ({rate:.1f} CRP/sec)")
        
        # Save to CSV if requested
        if csv_filename:
            os.makedirs(os.path.dirname(os.path.abspath(csv_filename)), exist_ok=True)
            with open(csv_filename, mode='w', newline='') as f:
                writer = csv.DictWriter(f, fieldnames=["Index", "Challenge_Hex", "Response_Bit", "Send_State", "Mode"])
                writer.writeheader()
                writer.writerows(crp_rows)
            print(f"[SAVED] Exported {total} CRPs to CSV: {csv_filename}")

        return np.array(responses, dtype=np.int32), np.array(states, dtype=np.int32)

    def evaluate_hardware_reliability(self, challenge, num_trials=1000):
        """
        Evaluates the same challenge repeatedly on the physical silicon
        to measure true hardware intra-chip reliability (Eq. 21).
        """
        print(f"[RELIABILITY TEST] Evaluating 1 challenge repeatedly {num_trials} times...")
        responses = []
        for _ in range(num_trials):
            res = self.evaluate_challenge(challenge)
            responses.append(res["response"])
        
        responses = np.array(responses)
        majority_bit = 1 if np.sum(responses) >= (num_trials / 2) else 0
        matching = np.sum(responses == majority_bit)
        reliability = (matching / num_trials) * 100.0
        print(f"  -> Majority Response Bit : {majority_bit}")
        print(f"  -> Stable Repetitions    : {matching}/{num_trials}")
        print(f"  -> Intra-Chip Reliability: {reliability:.2f}%")
        return reliability

    def close(self):
        if self.ser and self.ser.is_open:
            self.ser.close()
            print("[INFO] Serial connection closed.")

def parse_args():
    parser = argparse.ArgumentParser(description="Basys-3 RMC PUF USB-UART Client")
    parser.add_argument("--port", type=str, default=None, help="COM port (e.g., COM3)")
    parser.add_argument("--mock", action="store_true", help="Force software mock mode (for testing without board)")
    parser.add_argument("--num_crps", type=int, default=50, help="Number of CRPs to evaluate (default: 50)")
    parser.add_argument("--reliability_test", action="store_true", help="Run 1,000-trial same-challenge reliability test")
    parser.add_argument("--output_csv", type=str, default=None, help="Path to save harvested CRPs (CSV)")
    return parser.parse_args()

if __name__ == "__main__":
    args = parse_args()

    print("\n" + "=" * 70)
    print("  BASYS-3 HARDWARE RMC PUF USB-UART CLIENT")
    print("  IEEE TVLSI 2026: Huang et al. | Digilent Basys-3 (Artix-7)")
    print("=" * 70)

    try:
        client = Basys3RMCPUFClient(port=args.port, mock_mode=args.mock)
    except Exception as e:
        print(e)
        sys.exit(1)

    print("\n[1] Pinging Hardware PUF Core...")
    board_id = client.ping()
    print(f"    -> Hardware Identity: {board_id}")

    if args.reliability_test:
        print("\n[2] Performing Single-Challenge Physical Reliability Test...")
        test_chal = 0xA5A5_5A5A_F0F0_0F0F
        client.evaluate_hardware_reliability(test_chal, num_trials=1000)
    else:
        print(f"\n[2] Collecting {args.num_crps} CRPs...")
        rng = np.random.RandomState(123)
        sample_challenges = rng.randint(0, 2, size=(args.num_crps, 64), dtype=np.int32)
        
        csv_file = args.output_csv or f"reports/crp_dataset_{datetime.now().strftime('%Y%m%d_%H%M%S')}.csv"
        responses, states = client.collect_dataset(sample_challenges, csv_filename=csv_file)

        ones_count = np.sum(responses)
        zeros_count = len(responses) - ones_count
        print(f"\n    Sample Statistics:")
        print(f"      - Total CRPs Evaluated : {len(responses)}")
        print(f"      - Responses = 1        : {ones_count} ({ones_count / len(responses) * 100:.1f}%)")
        print(f"      - Responses = 0        : {zeros_count} ({zeros_count / len(responses) * 100:.1f}%)")
        print(f"      - Uniformity           : {ones_count / len(responses) * 100:.2f}% (Target: 50.0%)")

    client.close()
    print("\n" + "=" * 70)
    print("  CLIENT EXECUTION COMPLETED SUCCESSFULLY!")
    print("=" * 70 + "\n")
