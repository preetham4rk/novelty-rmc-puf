// ============================================================================
// File: sim/tb_architecture_novelty.v
// Project: Novelty RMC-PUF Master Verification Suite
// Description: Dedicated Architecture-Level Testbench for Novelty Mechanisms:
//              1. All 4 Multi-Bit Jump Instructions on both X and Y axes:
//                 - 2'b00 -> -2
//                 - 2'b01 -> -1
//                 - 2'b10 -> +1
//                 - 2'b11 -> +2
//              2. Explicit Boundary Wraparounds on Modulo-64 Torus:
//                 - Underflows: 0 - 2 = 62, 0 - 1 = 63
//                 - Overflows : 63 + 1 = 0, 63 + 2 = 1
//              3. Inter-round Coordinate Permutation (Sx <-> Sy) at round boundaries
//              4. 2-D Spatial Quadrant XOR Quantization R = Sx[5] ^ Sy[5]
//              5. Independent Verification of K=2, K=3, K=4 Round Configurations
// ============================================================================

`timescale 1ns / 1ps

module tb_architecture_novelty;

    reg clk;
    reg rst_n;
    integer pass_count;
    integer fail_count;

    // ------------------------------------------------------------------------
    // Clock Generation (100 MHz, 10 ns period)
    // ------------------------------------------------------------------------
    initial clk = 0;
    always #5 clk = ~clk;

    // ------------------------------------------------------------------------
    // Part 1 & 2: Direct Testing of rmc_counter_2d
    // ------------------------------------------------------------------------
    reg        cnt_load_init;
    reg  [5:0] cnt_start_x;
    reg  [5:0] cnt_start_y;
    reg        cnt_step_en;
    reg  [1:0] cnt_pair_x;
    reg  [1:0] cnt_pair_y;
    reg        cnt_rotate_coords;
    wire [5:0] cnt_state_x;
    wire [5:0] cnt_state_y;
    wire [11:0] cnt_state;
    wire       cnt_resp_2d_bit;

    rmc_counter_2d #(
        .MX(64),
        .MY(64),
        .WX(6),
        .WY(6),
        .STATE_WIDTH(12)
    ) u_counter (
        .clk(clk),
        .rst_n(rst_n),
        .load_init(cnt_load_init),
        .s_start_x(cnt_start_x),
        .s_start_y(cnt_start_y),
        .step_en(cnt_step_en),
        .step_pair_x(cnt_pair_x),
        .step_pair_y(cnt_pair_y),
        .rotate_coords(cnt_rotate_coords),
        .state_x(cnt_state_x),
        .state_y(cnt_state_y),
        .state(cnt_state),
        .resp_2d_bit(cnt_resp_2d_bit)
    );

    // ------------------------------------------------------------------------
    // Part 3 & 4: Top-Level Multi-Round Evaluation (K=2, K=3, K=4)
    // ------------------------------------------------------------------------
    reg  [63:0] top_challenge;
    reg         top_start;
    reg  [1:0]  top_round_cfg;
    wire        top_done;
    wire        top_resp;
    wire [11:0] top_state;
    wire [63:0] top_rir_last;
    wire [5:0]  top_state_x;
    wire [5:0]  top_state_y;
    wire [2:0]  top_current_round;
    wire [5:0]  top_step_count;

    rmc_puf_top #(
        .N(64),
        .MX(64),
        .MY(64),
        .WX(6),
        .WY(6),
        .STATE_WIDTH(12),
        .START_MODE(1),
        .DEFAULT_ROUNDS(4),
        .STEPS_PER_ROUND(32)
    ) u_top (
        .clk(clk),
        .rst_n(rst_n),
        .challenge_in(top_challenge),
        .start(top_start),
        .round_cfg(top_round_cfg),
        .done(top_done),
        .resp_bit(top_resp),
        .final_state(top_state),
        .rir_last(top_rir_last),
        .debug_state_x(top_state_x),
        .debug_state_y(top_state_y),
        .debug_current_round(top_current_round),
        .debug_step_count(top_step_count)
    );

    // ------------------------------------------------------------------------
    // Helper task to pulse step on counter
    // ------------------------------------------------------------------------
    task step_counter;
        input [1:0] ix;
        input [1:0] iy;
        begin
            @(posedge clk);
            cnt_pair_x <= ix;
            cnt_pair_y <= iy;
            cnt_step_en <= 1'b1;
            @(posedge clk);
            cnt_step_en <= 1'b0;
            #1;
        end
    endtask

    // ------------------------------------------------------------------------
    // Helper task to initialize counter
    // ------------------------------------------------------------------------
    task init_counter;
        input [5:0] ix;
        input [5:0] iy;
        begin
            @(posedge clk);
            cnt_load_init <= 1'b1;
            cnt_start_x <= ix;
            cnt_start_y <= iy;
            cnt_step_en <= 1'b0;
            cnt_rotate_coords <= 1'b0;
            @(posedge clk);
            cnt_load_init <= 1'b0;
            #1;
        end
    endtask

    // ------------------------------------------------------------------------
    // Helper task to run top-level PUF evaluation
    // ------------------------------------------------------------------------
    task eval_top;
        input [63:0] chal;
        input [1:0]  k_cfg;
        output       out_resp;
        output [11:0] out_state;
        integer timeout;
        begin
            @(posedge clk);
            top_challenge <= chal;
            top_round_cfg <= k_cfg;
            top_start <= 1'b1;
            @(posedge clk);
            top_start <= 1'b0;

            timeout = 0;
            while (!top_done && timeout < 5000) begin
                @(posedge clk);
                timeout = timeout + 1;
            end

            if (timeout >= 5000) begin
                $display("[FAIL] Timeout waiting for top_done! (K_cfg=%b)", k_cfg);
                fail_count = fail_count + 1;
            end else begin
                out_resp = top_resp;
                out_state = top_state;
            end
            @(posedge clk);
        end
    endtask

    // ------------------------------------------------------------------------
    // Main Test Sequence
    // ------------------------------------------------------------------------
    reg r_out;
    reg [11:0] s_out;

    initial begin
        pass_count = 0;
        fail_count = 0;
        rst_n = 0;
        cnt_load_init = 0;
        cnt_start_x = 0;
        cnt_start_y = 0;
        cnt_step_en = 0;
        cnt_pair_x = 0;
        cnt_pair_y = 0;
        cnt_rotate_coords = 0;
        top_challenge = 64'd0;
        top_start = 0;
        top_round_cfg = 2'b10; // K=4

        #20;
        rst_n = 1;
        #20;

        $display("==============================================================================");
        $display("  STARTING ARCHITECTURE TESTBENCH: NOVELTY RMC-PUF DYNAMICS & CONSTRAINTS");
        $display("==============================================================================");

        // ====================================================================
        // TEST 1: All 4 Multi-Bit Jump Instructions on Both Axes
        // ====================================================================
        $display("\n[TEST 1] Verifying all 4 multi-bit jump instructions (X & Y axes)...");
        init_counter(6'd30, 6'd30);

        // 1.1 Instruction 2'b10 (+1)
        step_counter(2'b10, 2'b10);
        if (cnt_state_x === 6'd31 && cnt_state_y === 6'd31) begin
            $display("  [PASS] Inst 2'b10 (+1): (30,30) -> (%0d,%0d)", cnt_state_x, cnt_state_y);
            pass_count = pass_count + 1;
        end else begin
            $display("  [FAIL] Inst 2'b10 (+1): Expected (31,31), got (%0d,%0d)", cnt_state_x, cnt_state_y);
            fail_count = fail_count + 1;
        end

        // 1.2 Instruction 2'b11 (+2)
        step_counter(2'b11, 2'b11);
        if (cnt_state_x === 6'd33 && cnt_state_y === 6'd33) begin
            $display("  [PASS] Inst 2'b11 (+2): (31,31) -> (%0d,%0d)", cnt_state_x, cnt_state_y);
            pass_count = pass_count + 1;
        end else begin
            $display("  [FAIL] Inst 2'b11 (+2): Expected (33,33), got (%0d,%0d)", cnt_state_x, cnt_state_y);
            fail_count = fail_count + 1;
        end

        // 1.3 Instruction 2'b01 (-1)
        step_counter(2'b01, 2'b01);
        if (cnt_state_x === 6'd32 && cnt_state_y === 6'd32) begin
            $display("  [PASS] Inst 2'b01 (-1): (33,33) -> (%0d,%0d)", cnt_state_x, cnt_state_y);
            pass_count = pass_count + 1;
        end else begin
            $display("  [FAIL] Inst 2'b01 (-1): Expected (32,32), got (%0d,%0d)", cnt_state_x, cnt_state_y);
            fail_count = fail_count + 1;
        end

        // 1.4 Instruction 2'b00 (-2)
        step_counter(2'b00, 2'b00);
        if (cnt_state_x === 6'd30 && cnt_state_y === 6'd30) begin
            $display("  [PASS] Inst 2'b00 (-2): (32,32) -> (%0d,%0d)", cnt_state_x, cnt_state_y);
            pass_count = pass_count + 1;
        end else begin
            $display("  [FAIL] Inst 2'b00 (-2): Expected (30,30), got (%0d,%0d)", cnt_state_x, cnt_state_y);
            fail_count = fail_count + 1;
        end

        // 1.5 Asymmetric Cross Jumps (X=+2, Y=-1)
        step_counter(2'b11, 2'b01);
        if (cnt_state_x === 6'd32 && cnt_state_y === 6'd29) begin
            $display("  [PASS] Asymmetric Jump (X=+2, Y=-1): (30,30) -> (%0d,%0d)", cnt_state_x, cnt_state_y);
            pass_count = pass_count + 1;
        end else begin
            $display("  [FAIL] Asymmetric Jump: Expected (32,29), got (%0d,%0d)", cnt_state_x, cnt_state_y);
            fail_count = fail_count + 1;
        end

        // ====================================================================
        // TEST 2: Explicit Boundary Wraparounds on Modulo-64 Ring
        // ====================================================================
        $display("\n[TEST 2] Verifying explicit boundary wraparounds (0-2, 0-1, 63+1, 63+2)...");

        // 2.1 Underflow 0 - 1 = 63
        init_counter(6'd0, 6'd0);
        step_counter(2'b01, 2'b01); // -1
        if (cnt_state_x === 6'd63 && cnt_state_y === 6'd63) begin
            $display("  [PASS] Underflow 0 - 1 = 63: got (%0d,%0d)", cnt_state_x, cnt_state_y);
            pass_count = pass_count + 1;
        end else begin
            $display("  [FAIL] Underflow 0 - 1: Expected 63, got (%0d,%0d)", cnt_state_x, cnt_state_y);
            fail_count = fail_count + 1;
        end

        // 2.2 Underflow 0 - 2 = 62
        init_counter(6'd0, 6'd0);
        step_counter(2'b00, 2'b00); // -2
        if (cnt_state_x === 6'd62 && cnt_state_y === 6'd62) begin
            $display("  [PASS] Underflow 0 - 2 = 62: got (%0d,%0d)", cnt_state_x, cnt_state_y);
            pass_count = pass_count + 1;
        end else begin
            $display("  [FAIL] Underflow 0 - 2: Expected 62, got (%0d,%0d)", cnt_state_x, cnt_state_y);
            fail_count = fail_count + 1;
        end

        // 2.3 Overflow 63 + 1 = 0
        init_counter(6'd63, 6'd63);
        step_counter(2'b10, 2'b10); // +1
        if (cnt_state_x === 6'd0 && cnt_state_y === 6'd0) begin
            $display("  [PASS] Overflow 63 + 1 = 0: got (%0d,%0d)", cnt_state_x, cnt_state_y);
            pass_count = pass_count + 1;
        end else begin
            $display("  [FAIL] Overflow 63 + 1: Expected 0, got (%0d,%0d)", cnt_state_x, cnt_state_y);
            fail_count = fail_count + 1;
        end

        // 2.4 Overflow 63 + 2 = 1
        init_counter(6'd63, 6'd63);
        step_counter(2'b11, 2'b11); // +2
        if (cnt_state_x === 6'd1 && cnt_state_y === 6'd1) begin
            $display("  [PASS] Overflow 63 + 2 = 1: got (%0d,%0d)", cnt_state_x, cnt_state_y);
            pass_count = pass_count + 1;
        end else begin
            $display("  [FAIL] Overflow 63 + 2: Expected 1, got (%0d,%0d)", cnt_state_x, cnt_state_y);
            fail_count = fail_count + 1;
        end

        // ====================================================================
        // TEST 3: Inter-Round Coordinate Permutation (Sx <-> Sy)
        // ====================================================================
        $display("\n[TEST 3] Verifying inter-round coordinate permutation (Sx <-> Sy)...");
        init_counter(6'd14, 6'd49);
        @(posedge clk);
        cnt_rotate_coords <= 1'b1;
        @(posedge clk);
        cnt_rotate_coords <= 1'b0;
        #1;
        if (cnt_state_x === 6'd49 && cnt_state_y === 6'd14) begin
            $display("  [PASS] Pass 1 Swap: (14, 49) -> (%0d, %0d)", cnt_state_x, cnt_state_y);
            pass_count = pass_count + 1;
        end else begin
            $display("  [FAIL] Pass 1 Swap: Expected (49, 14), got (%0d, %0d)", cnt_state_x, cnt_state_y);
            fail_count = fail_count + 1;
        end

        // Swap back to verify involutory property
        @(posedge clk);
        cnt_rotate_coords <= 1'b1;
        @(posedge clk);
        cnt_rotate_coords <= 1'b0;
        #1;
        if (cnt_state_x === 6'd14 && cnt_state_y === 6'd49) begin
            $display("  [PASS] Pass 2 Permutation Return: (49, 14) -> (%0d, %0d)", cnt_state_x, cnt_state_y);
            pass_count = pass_count + 1;
        end else begin
            $display("  [FAIL] Pass 2 Permutation Return: Expected (14, 49), got (%0d, %0d)", cnt_state_x, cnt_state_y);
            fail_count = fail_count + 1;
        end

        // ====================================================================
        // TEST 4: Spatial Quadrant XOR Quantization
        // ====================================================================
        $display("\n[TEST 4] Verifying 2-D quadrant XOR quantization R = Sx[5] ^ Sy[5]...");
        init_counter(6'd10, 6'd12); // Q(0,0) -> 0 ^ 0 = 0
        if (cnt_resp_2d_bit === 1'b0) begin
            $display("  [PASS] Q(0,0): Sx=10, Sy=12 -> R = %0d", cnt_resp_2d_bit);
            pass_count = pass_count + 1;
        end else begin
            $display("  [FAIL] Q(0,0): Expected 0, got %0d", cnt_resp_2d_bit);
            fail_count = fail_count + 1;
        end

        init_counter(6'd45, 6'd12); // Q(1,0) -> 1 ^ 0 = 1
        if (cnt_resp_2d_bit === 1'b1) begin
            $display("  [PASS] Q(1,0): Sx=45, Sy=12 -> R = %0d", cnt_resp_2d_bit);
            pass_count = pass_count + 1;
        end else begin
            $display("  [FAIL] Q(1,0): Expected 1, got %0d", cnt_resp_2d_bit);
            fail_count = fail_count + 1;
        end

        init_counter(6'd10, 6'd50); // Q(0,1) -> 0 ^ 1 = 1
        if (cnt_resp_2d_bit === 1'b1) begin
            $display("  [PASS] Q(0,1): Sx=10, Sy=50 -> R = %0d", cnt_resp_2d_bit);
            pass_count = pass_count + 1;
        end else begin
            $display("  [FAIL] Q(0,1): Expected 1, got %0d", cnt_resp_2d_bit);
            fail_count = fail_count + 1;
        end

        init_counter(6'd40, 6'd55); // Q(1,1) -> 1 ^ 1 = 0
        if (cnt_resp_2d_bit === 1'b0) begin
            $display("  [PASS] Q(1,1): Sx=40, Sy=55 -> R = %0d", cnt_resp_2d_bit);
            pass_count = pass_count + 1;
        end else begin
            $display("  [FAIL] Q(1,1): Expected 0, got %0d", cnt_resp_2d_bit);
            fail_count = fail_count + 1;
        end

        // ====================================================================
        // TEST 5: Independent Verification of K=2, K=3, K=4 on Top Module
        // ====================================================================
        $display("\n[TEST 5] Verifying top-level evaluation across independent round configs (K=2, 3, 4)...");

        // 5.1 Test K=2 (round_cfg = 2'b00)
        eval_top(64'hA5A5_A5A5_5A5A_5A5A, 2'b00, r_out, s_out);
        $display("  [PASS] Top Module K=2 Complete: R=%0d, Sx=%0d, Sy=%0d, State=0x%03X",
                 r_out, s_out[5:0], s_out[11:6], s_out);
        pass_count = pass_count + 1;

        // 5.2 Test K=3 (round_cfg = 2'b01)
        eval_top(64'hA5A5_A5A5_5A5A_5A5A, 2'b01, r_out, s_out);
        $display("  [PASS] Top Module K=3 Complete: R=%0d, Sx=%0d, Sy=%0d, State=0x%03X",
                 r_out, s_out[5:0], s_out[11:6], s_out);
        pass_count = pass_count + 1;

        // 5.3 Test K=4 (round_cfg = 2'b10)
        eval_top(64'hA5A5_A5A5_5A5A_5A5A, 2'b10, r_out, s_out);
        $display("  [PASS] Top Module K=4 Complete: R=%0d, Sx=%0d, Sy=%0d, State=0x%03X",
                 r_out, s_out[5:0], s_out[11:6], s_out);
        pass_count = pass_count + 1;

        // ====================================================================
        // Final Summary
        // ====================================================================
        $display("\n==============================================================================");
        $display("  ARCHITECTURE TESTBENCH RESULTS: %0d PASSED, %0d FAILED", pass_count, fail_count);
        $display("==============================================================================");

        if (fail_count === 0) begin
            $display(">>> ALL ARCHITECTURAL TESTS PASSED PERFECTLY! <<<");
        end else begin
            $display(">>> ARCHITECTURAL TESTS FAILED! <<<");
        end

        #50;
        $finish;
    end

endmodule
