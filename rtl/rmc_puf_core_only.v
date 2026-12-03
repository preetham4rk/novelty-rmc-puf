// ============================================================================
// File: rtl/rmc_puf_core_only.v
// Project: Basys3 Novelty RMC PUF (novelty_project)
// Description: Pure Standalone Novelty RMC PUF Core without UART or Board I/O Logic.
//              Used for exact resource utilization benchmarking.
//              Synthesizes ONLY:
//              - N-stage symmetrical APUF delay line
//              - 2-D Toroidal Markov state counter with multi-bit jumps
//              - 2-D Shift register & dynamic multi-round recursive feedback
//              - Core multi-round FSM and 2-D Torus spatial quantization
// ============================================================================

`timescale 1ns / 1ps

module rmc_puf_core_only #(
    parameter N = 64,                         // APUF stages (32, 64, 128)
    parameter MX = 64,                        // 2-D grid width (64 for 64x64 torus)
    parameter MY = 64,                        // 2-D grid height (64 for 64x64 torus)
    parameter WX = 6,                         // clog2(MX)
    parameter WY = 6,                         // clog2(MY)
    parameter STATE_WIDTH = 12,               // WX + WY = 12 bits (4096 states)
    parameter START_MODE = 1,                 // 0: Rir-derived, 1: Challenge-derived, 2: Fixed zero
    parameter DEFAULT_ROUNDS = 4,             // Novelty 3: K > 2 rounds (K=4)
    parameter STEPS_PER_ROUND = 32            // Markov transition steps per round
)(
    input  wire                   clk,         // 100 MHz clock
    input  wire                   rst_n,       // Active-low synchronous reset
    input  wire                   start,       // Evaluation trigger
    input  wire [N-1:0]           challenge_in,// N-bit input challenge
    input  wire [1:0]             round_cfg,   // 00: K=2, 01: K=3, 10/11: K=4 rounds
    output wire                   done,        // Evaluation complete
    output wire                   resp_bit     // 1-bit final response
);

    wire [STATE_WIDTH-1:0] final_state_internal;
    wire [N-1:0]           rir_last_internal;

    rmc_puf_top #(
        .N(N),
        .MX(MX),
        .MY(MY),
        .WX(WX),
        .WY(WY),
        .STATE_WIDTH(STATE_WIDTH),
        .START_MODE(START_MODE),
        .DEFAULT_ROUNDS(DEFAULT_ROUNDS),
        .STEPS_PER_ROUND(32)
    ) u_core (
        .clk(clk),
        .rst_n(rst_n),
        .start(start),
        .challenge_in(challenge_in),
        .round_cfg(round_cfg),
        .done(done),
        .resp_bit(resp_bit),
        .final_state(final_state_internal),
        .rir_last(rir_last_internal),
        .debug_state_x(),
        .debug_state_y(),
        .debug_current_round(),
        .debug_step_count()
    );

endmodule
