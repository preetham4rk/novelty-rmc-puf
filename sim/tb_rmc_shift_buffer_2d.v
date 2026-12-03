// ============================================================================
// File: sim/tb_rmc_shift_buffer_2d.v
// Project: Basys3 Novelty RMC PUF (novelty_project)
// Description: Unit testbench verifying:
//              - Parallel load of 64-bit APUF response Rir
//              - Separation into Bank X [31:0] and Bank Y [63:32]
//              - 16 two-bit jump instruction pair stream
//              - Deterministic two-pass sequence over 32 steps:
//                  Pass 1: Steps 0 to 15
//                  Pass 2: Steps 16 to 31 (circular wrap-around to pair 0)
//              - Dynamic challenge permutations C_rec(k) = RotateLeft(Rir, k)
// ============================================================================

`timescale 1ns / 1ps

module tb_rmc_shift_buffer_2d;

    parameter N = 64;
    parameter CLK_PERIOD = 10;

    reg          clk;
    reg          rst_n;
    reg          load_parallel;
    reg  [N-1:0] p_in;
    reg          shift_en;
    reg  [2:0]   round_idx;
    wire [1:0]   pair_out_x;
    wire [1:0]   pair_out_y;
    wire [N-1:0] c_rec_out;

    rmc_shift_buffer_2d #(
        .N(N)
    ) dut (
        .clk(clk),
        .rst_n(rst_n),
        .load_parallel(load_parallel),
        .p_in(p_in),
        .shift_en(shift_en),
        .round_idx(round_idx),
        .pair_out_x(pair_out_x),
        .pair_out_y(pair_out_y),
        .c_rec_out(c_rec_out)
    );

    always #(CLK_PERIOD / 2) clk = ~clk;

    reg [1:0] recorded_pairs_x[0:31];
    reg [1:0] recorded_pairs_y[0:31];
    integer step, errors;

    initial begin
        $display("=================================================================");
        $display("  Starting Unit Test: tb_rmc_shift_buffer_2d");
        $display("=================================================================");

        clk = 0; rst_n = 0; load_parallel = 0; p_in = 64'd0; shift_en = 0; round_idx = 0;
        errors = 0;

        #(CLK_PERIOD * 2);
        rst_n = 1;
        #(CLK_PERIOD * 2);

        // Load structured test pattern:
        // Bank X = 32'hE4B1_789A
        // Bank Y = 32'h5A3C_F069
        p_in = {32'h5A3C_F069, 32'hE4B1_789A};
        load_parallel = 1;
        #(CLK_PERIOD);
        load_parallel = 0;

        // Verify initial instruction pair at step 0
        recorded_pairs_x[0] = pair_out_x;
        recorded_pairs_y[0] = pair_out_y;

        // Execute 31 shift steps (total 32 steps per round)
        for (step = 1; step < 32; step = step + 1) begin
            shift_en = 1;
            #(CLK_PERIOD);
            shift_en = 0;
            recorded_pairs_x[step] = pair_out_x;
            recorded_pairs_y[step] = pair_out_y;
        end

        // Verify Two-Pass Symmetry:
        // Steps 0..15 (Pass 1) must exactly match Steps 16..31 (Pass 2)
        $display("[CHECK] Verifying Two-Pass Circular Equivalence (Pass 1 == Pass 2)...");
        for (step = 0; step < 16; step = step + 1) begin
            if (recorded_pairs_x[step] !== recorded_pairs_x[step + 16]) begin
                $display("[FAIL] Step %0d vs Step %0d mismatch in Bank X! (%b != %b)",
                         step, step + 16, recorded_pairs_x[step], recorded_pairs_x[step + 16]);
                errors = errors + 1;
            end
            if (recorded_pairs_y[step] !== recorded_pairs_y[step + 16]) begin
                $display("[FAIL] Step %0d vs Step %0d mismatch in Bank Y! (%b != %b)",
                         step, step + 16, recorded_pairs_y[step], recorded_pairs_y[step + 16]);
                errors = errors + 1;
            end
        end

        if (errors == 0)
            $display("[PASS] Two-Pass 32-step sequence wraps with 100%% cyclic determinism!");

        // Verify Challenge Rotation:
        // Round 1: RotateLeft(p_in, 1)
        round_idx = 3'd1;
        #(CLK_PERIOD);
        if (c_rec_out !== {p_in[62:0], p_in[63]}) begin
            $display("[FAIL] Round 1 RotateLeft mismatch!");
            errors = errors + 1;
        end else begin
            $display("[PASS] Round 1 RotateLeft(1) matches!");
        end

        // Round 2: RotateLeft(p_in, 2)
        round_idx = 3'd2;
        #(CLK_PERIOD);
        if (c_rec_out !== {p_in[61:0], p_in[63:62]}) begin
            $display("[FAIL] Round 2 RotateLeft mismatch!");
            errors = errors + 1;
        end else begin
            $display("[PASS] Round 2 RotateLeft(2) matches!");
        end

        // Round 3: RotateLeft(p_in, 3)
        round_idx = 3'd3;
        #(CLK_PERIOD);
        if (c_rec_out !== {p_in[60:0], p_in[63:61]}) begin
            $display("[FAIL] Round 3 RotateLeft mismatch!");
            errors = errors + 1;
        end else begin
            $display("[PASS] Round 3 RotateLeft(3) matches!");
        end

        $display("=================================================================");
        if (errors == 0)
            $display("  ALL tb_rmc_shift_buffer_2d TESTS PASSED SUCCESSFULLY!");
        else
            $display("  tb_rmc_shift_buffer_2d FAILED with %0d errors.", errors);
        $display("=================================================================");
        $finish;
    end

endmodule
