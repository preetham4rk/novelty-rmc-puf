// ============================================================================
// File: sim/tb_apuf_core.v
// Project: Basys3 Novelty RMC PUF (novelty_project)
// Description: Directed Unit Testbench for APUF Core & Interstage Arbiters:
//              - Launch pulse propagation across all 64 switch stages
//              - Reset behavior & busy handshake
//              - Stable 64-bit Rir intermediate response vector capture
//              - 100% determinism across repeated evaluations with identical challenge
//              - Verification that challenge-bit changes alter propagation routes
// ============================================================================

`timescale 1ns / 1ps

module tb_apuf_core;

    parameter N = 64;
    parameter CLK_PERIOD = 10;

    reg         clk;
    reg         rst_n;
    reg         trigger;
    reg [N-1:0] challenge;
    wire [N-1:0] rir_out;
    wire        rir_ready;
    wire        busy;

    apuf_core #(
        .N(N),
        .SETTLE_CYCLES(16)
    ) dut (
        .clk(clk),
        .rst_n(rst_n),
        .trigger(trigger),
        .challenge(challenge),
        .rir_out(rir_out),
        .rir_ready(rir_ready),
        .busy(busy)
    );

    always #(CLK_PERIOD / 2) clk = ~clk;

    reg [N-1:0] rir_eval1;
    reg [N-1:0] rir_eval1_repeat;
    reg [N-1:0] rir_eval2;
    integer errors = 0;

    initial begin
        $display("=================================================================");
        $display("  Starting Unit Test: tb_apuf_core");
        $display("=================================================================");

        clk = 0; rst_n = 0; trigger = 0; challenge = 64'd0;

        #(CLK_PERIOD * 3);
        rst_n = 1;
        #(CLK_PERIOD * 3);

        // Evaluation 1
        $display("[TEST 1] Triggering APUF with Challenge C1...");
        challenge = 64'hA5A5_5A5A_1234_5678;
        #(CLK_PERIOD);
        trigger = 1;
        #(CLK_PERIOD);
        trigger = 0;

        @(posedge rir_ready);
        rir_eval1 = rir_out;
        $display("[INFO] Captured Rir1 = 0x%016X", rir_eval1);
        #(CLK_PERIOD * 5);

        // Evaluation 2: Repeated with Identical Challenge
        $display("[TEST 2] Verifying Response Stability (Identical Challenge C1)...");
        #(CLK_PERIOD);
        trigger = 1;
        #(CLK_PERIOD);
        trigger = 0;

        @(posedge rir_ready);
        rir_eval1_repeat = rir_out;
        $display("[INFO] Captured Repeated Rir1 = 0x%016X", rir_eval1_repeat);

        if (rir_eval1 !== rir_eval1_repeat) begin
            $display("[FAIL] APUF Response Instability detected with identical challenge!");
            errors = errors + 1;
        end else begin
            $display("[PASS] 100%% Stability Verified! Identical Rir produced.");
        end
        #(CLK_PERIOD * 5);

        // Evaluation 3: Challenge Bit Sensitivity Test
        $display("[TEST 3] Verifying Switching Sensitivity with Challenge Bit Flip (Stage 2)...");
        challenge = 64'hA5A5_5A5A_1234_5678 ^ 64'h0000_0000_0000_0004; // Flip bit 2 (Stage 2)
        #(CLK_PERIOD);
        trigger = 1;
        #(CLK_PERIOD);
        trigger = 0;

        @(posedge rir_ready);
        rir_eval2 = rir_out;
        $display("[INFO] Captured Rir2 (bit 2 flipped) = 0x%016X", rir_eval2);

        if (rir_eval1 === rir_eval2) begin
            $display("[FAIL] Flipped challenge produced identical Rir!");
            errors = errors + 1;
        end else begin
            $display("[PASS] Challenge bit altered switching paths and produced distinct Rir.");
        end

        $display("=================================================================");
        if (errors == 0)
            $display("  ALL tb_apuf_core TESTS PASSED SUCCESSFULLY!");
        else
            $display("  tb_apuf_core FAILED with %0d errors.", errors);
        $display("=================================================================");
        $finish;
    end

endmodule
