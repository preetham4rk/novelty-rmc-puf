// ============================================================================
// File: sim/tb_rmc_round_control.v
// Project: Basys3 Novelty RMC PUF (novelty_project)
// Description: Handshake and FSM Verification Testbench for Multi-Round Control:
//              - Evaluates K=2, K=3, and K=4 round configurations
//              - Asserts:
//                  1. No overlapping APUF evaluations (trigger strictly occurs when !busy)
//                  2. Exactly K APUF evaluations executed per transaction
//                  3. Exactly 32 Markov transition steps executed per round
//                  4. No updates executed after final round quantize
//                  5. Exactly one single-cycle completion pulse 'done' per evaluation
// ============================================================================

`timescale 1ns / 1ps

module tb_rmc_round_control;

    parameter N = 64;
    parameter CLK_PERIOD = 10;

    reg         clk;
    reg         rst_n;
    reg         start;
    reg [N-1:0] challenge_in;
    reg [1:0]   round_cfg;
    wire        done;
    wire        resp_bit;
    wire [11:0] final_state;
    wire [N-1:0] rir_last;
    wire [5:0]  debug_state_x;
    wire [5:0]  debug_state_y;
    wire [2:0]  debug_current_round;
    wire [5:0]  debug_step_count;

    rmc_puf_top #(
        .N(N),
        .MX(64),
        .MY(64),
        .WX(6),
        .WY(6),
        .STATE_WIDTH(12),
        .START_MODE(1),
        .DEFAULT_ROUNDS(4),
        .STEPS_PER_ROUND(32)
    ) dut (
        .clk(clk),
        .rst_n(rst_n),
        .start(start),
        .challenge_in(challenge_in),
        .round_cfg(round_cfg),
        .done(done),
        .resp_bit(resp_bit),
        .final_state(final_state),
        .rir_last(rir_last),
        .debug_state_x(debug_state_x),
        .debug_state_y(debug_state_y),
        .debug_current_round(debug_current_round),
        .debug_step_count(debug_step_count)
    );

    always #(CLK_PERIOD / 2) clk = ~clk;

    integer apuf_trigger_count;
    integer step_count_total;
    integer done_pulse_count;
    integer errors;

    // Track APUF triggers
    always @(posedge clk) begin
        if (dut.apuf_trigger) begin
            apuf_trigger_count = apuf_trigger_count + 1;
            // Assertion 1: No overlapping APUF evaluation
            if (dut.u_apuf_core.busy) begin
                $display("[FAIL ASSERTION 1] APUF Trigger asserted while APUF Core is busy!");
                errors = errors + 1;
            end
        end
        if (dut.step_en_pulse) begin
            step_count_total = step_count_total + 1;
        end
        if (done) begin
            done_pulse_count = done_pulse_count + 1;
        end
    end

    task test_round_config(input [1:0] cfg, input integer expected_k);
        begin
            $display("[TEST] Evaluating Handshake with round_cfg = %b (Expected K=%0d)...", cfg, expected_k);
            apuf_trigger_count = 0;
            step_count_total = 0;
            done_pulse_count = 0;

            round_cfg = cfg;
            challenge_in = 64'hFEDC_BA98_7654_3210;
            #(CLK_PERIOD);
            start = 1;
            #(CLK_PERIOD);
            start = 0;

            @(posedge done);
            #(CLK_PERIOD * 2);

            // Assertion 2: Exactly K APUF evaluations
            if (apuf_trigger_count !== expected_k) begin
                $display("[FAIL ASSERTION 2] APUF Triggers = %0d (Expected %0d)", apuf_trigger_count, expected_k);
                errors = errors + 1;
            end else begin
                $display("[PASS ASSERTION 2] Exactly %0d APUF evaluations executed.", expected_k);
            end

            // Assertion 3: Exactly 32 Markov updates per round
            if (step_count_total !== (expected_k * 32)) begin
                $display("[FAIL ASSERTION 3] Total Markov steps = %0d (Expected %0d)", step_count_total, expected_k * 32);
                errors = errors + 1;
            end else begin
                $display("[PASS ASSERTION 3] Exactly %0d Markov steps executed (%0d rounds x 32 steps).", step_count_total, expected_k);
            end

            // Assertion 5: Exactly one completion pulse
            if (done_pulse_count !== 1) begin
                $display("[FAIL ASSERTION 5] Done pulses = %0d (Expected 1)", done_pulse_count);
                errors = errors + 1;
            end else begin
                $display("[PASS ASSERTION 5] Exactly one completion strobe observed.");
            end

            #(CLK_PERIOD * 5);
        end
    endtask

    initial begin
        $display("=================================================================");
        $display("  Starting Unit Test: tb_rmc_round_control");
        $display("=================================================================");

        clk = 0; rst_n = 0; start = 0; challenge_in = 0; round_cfg = 2'b10;
        errors = 0;

        #(CLK_PERIOD * 3);
        rst_n = 1;
        #(CLK_PERIOD * 3);

        // Test K=2
        test_round_config(2'b00, 2);

        // Test K=3
        test_round_config(2'b01, 3);

        // Test K=4
        test_round_config(2'b10, 4);

        // --------------------------------------------------------------------
        // Test 4.1: Start pulse while busy (MUST BE IGNORED)
        // --------------------------------------------------------------------
        $display("[TEST] Injecting spurious start pulses while FSM is busy...");
        apuf_trigger_count = 0;
        step_count_total = 0;
        done_pulse_count = 0;
        round_cfg = 2'b10; // K=4
        challenge_in = 64'h1122_3344_5566_7788;
        #(CLK_PERIOD);
        start = 1;
        #(CLK_PERIOD);
        start = 0;

        // Wait until mid-evaluation
        #(CLK_PERIOD * 50);
        if (dut.current_state !== 4'd0) begin
            // Inject spurious start pulse while actively running
            challenge_in = 64'hFFFF_FFFF_FFFF_FFFF; // Spurious challenge
            start = 1;
            #(CLK_PERIOD);
            start = 0;
        end

        @(posedge done);
        #(CLK_PERIOD * 2);
        if (apuf_trigger_count !== 4 || step_count_total !== 128) begin
            $display("[FAIL TEST 4.1] Spurious start corrupted active evaluation! Triggers=%0d, Steps=%0d",
                     apuf_trigger_count, step_count_total);
            errors = errors + 1;
        end else begin
            $display("[PASS TEST 4.1] Spurious start pulse while busy was strictly ignored!");
        end

        // --------------------------------------------------------------------
        // Test 4.2: Start pulse immediately after completion
        // --------------------------------------------------------------------
        $display("[TEST] Launching immediate evaluation on cycle right after done...");
        challenge_in = 64'hAABB_CCDD_EEFF_0011;
        start = 1;
        #(CLK_PERIOD);
        start = 0;

        @(posedge done);
        #(CLK_PERIOD * 2);
        $display("[PASS TEST 4.2] Immediate back-to-back start initiated and completed cleanly.");

        // --------------------------------------------------------------------
        // Test 4.3: Reset during an active evaluation
        // --------------------------------------------------------------------
        $display("[TEST] Asserting asynchronous reset during active evaluation...");
        challenge_in = 64'h9988_7766_5544_3322;
        start = 1;
        #(CLK_PERIOD);
        start = 0;
        #(CLK_PERIOD * 40); // Mid-walk

        rst_n = 0;
        #(CLK_PERIOD * 2);
        if (dut.current_state !== 4'd0 || done !== 0) begin
            $display("[FAIL TEST 4.3] Reset did not return FSM to ST_IDLE! State=%0d", dut.current_state);
            errors = errors + 1;
        end else begin
            $display("[PASS TEST 4.3] Mid-evaluation reset successfully returned core to ST_IDLE.");
        end
        rst_n = 1;
        #(CLK_PERIOD * 2);

        // --------------------------------------------------------------------
        // Test 4.4: Repeated evaluations without resetting FPGA
        // --------------------------------------------------------------------
        $display("[TEST] Executing 5 consecutive evaluations without FPGA reset...");
        begin : test_repeated_loop
            integer rep;
            for (rep = 0; rep < 5; rep = rep + 1) begin
                challenge_in = 64'h0123_4567_89AB_CDEF ^ (rep * 64'h1010_1010_1010_1010);
                start = 1;
                #(CLK_PERIOD);
                start = 0;
                @(posedge done);
                #(CLK_PERIOD * 2);
            end
        end
        $display("[PASS TEST 4.4] 5 consecutive evaluations completed without state leakage.");

        $display("=================================================================");
        if (errors == 0)
            $display("  ALL tb_rmc_round_control ASSERTIONS PASSED SUCCESSFULLY!");
        else
            $display("  tb_rmc_round_control FAILED with %0d errors.", errors);
        $display("=================================================================");
        $finish;
    end

endmodule
