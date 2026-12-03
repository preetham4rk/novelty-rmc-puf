// ============================================================================
// File: rtl/rmc_shift_buffer_2d.v
// Project: Basys3 Novelty RMC PUF (novelty_project)
// Description: 2-D Dual-Axis Shift Buffer with Multi-Bit Jump Support:
//              - Splits N-bit APUF response Rir into two parallel banks:
//                  Bank X: Rir[N/2-1:0] -> streams 2-bit pairs for X-axis jumps
//                  Bank Y: Rir[N-1:N/2] -> streams 2-bit pairs for Y-axis jumps
//              - Two-Pass Cyclic Instruction Sequencing:
//                  For N=64, each bank holds 32 bits = 16 two-bit jump pairs.
//                  When evaluated over STEPS_PER_ROUND = 32 transition steps:
//                    * Pass 1 (Steps 0..15): Consumes the 16 APUF instruction pairs.
//                    * Pass 2 (Steps 16..31): The circular shift register
//                      ({buf[1:0], buf[31:2]}) completes a 360-degree rotation
//                      and deterministically repeats the 16-pair sequence for
//                      a second pass, avoiding zero-padding bias.
//              - Multi-Round Permutation Generator (Novelty 3):
//                  Dynamically generates C_rec(k) = RotateLeft(Rir, round_idx)
//                  for round_idx in {1, 2, 3...}.
// ============================================================================

`timescale 1ns / 1ps

module rmc_shift_buffer_2d #(
    parameter N = 64
)(
    input  wire         clk,
    input  wire         rst_n,
    input  wire         load_parallel, // Parallel load fresh Rir
    input  wire [N-1:0] p_in,          // Parallel N-bit input data
    input  wire         shift_en,      // Step enable for multi-bit stepping
    input  wire [2:0]   round_idx,     // Current round index (0 to K-1)
    output wire [1:0]   pair_out_x,    // 2-bit directive for X multi-bit jump
    output wire [1:0]   pair_out_y,    // 2-bit directive for Y multi-bit jump
    output wire [N-1:0] c_rec_out      // Multi-round recursive feedback challenge
);

    // Elaboration-time check
    initial begin
        if (N != 64) begin
            $fatal(1, "Config Error: rmc_shift_buffer_2d is parameterized strictly for N=64");
        end
    end

    localparam HALF_N = N / 2;

    reg [HALF_N-1:0] buf_x;
    reg [HALF_N-1:0] buf_y;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            buf_x <= {HALF_N{1'b0}};
            buf_y <= {HALF_N{1'b0}};
        end else if (load_parallel) begin
            buf_x <= p_in[HALF_N-1:0];
            buf_y <= p_in[N-1:HALF_N];
        end else if (shift_en) begin
            // Cyclic 2-bit right rotation preserves bits for extended walks
            buf_x <= {buf_x[1:0], buf_x[HALF_N-1:2]};
            buf_y <= {buf_y[1:0], buf_y[HALF_N-1:2]};
        end
    end

    // 2-bit directive pairs for simultaneous 2-D multi-bit jumps
    assign pair_out_x = buf_x[1:0];
    assign pair_out_y = buf_y[1:0];

    // ------------------------------------------------------------------------
    // Multi-Round Recursive Feedback Challenge Permutation (Novelty 3)
    // C_rec(k) = RotateLeft(p_in, round_idx)
    // For round 1 -> RotateLeft(p_in, 1) (Matches Huang et al.)
    // For round 2 -> RotateLeft(p_in, 2)
    // For round 3 -> RotateLeft(p_in, 3)
    // For round 4 -> RotateLeft(p_in, 4)
    // ------------------------------------------------------------------------
    reg [N-1:0] rotated_challenge;
    integer i;

    always @(*) begin
        case (round_idx)
            3'd1: rotated_challenge = {p_in[N-2:0], p_in[N-1]};               // Rot 1
            3'd2: rotated_challenge = {p_in[N-3:0], p_in[N-1:N-2]};           // Rot 2
            3'd3: rotated_challenge = {p_in[N-4:0], p_in[N-1:N-3]};           // Rot 3
            3'd4: rotated_challenge = {p_in[N-5:0], p_in[N-1:N-4]};           // Rot 4
            default: rotated_challenge = {p_in[N-2:0], p_in[N-1]};
        endcase
    end

    assign c_rec_out = rotated_challenge;

endmodule
