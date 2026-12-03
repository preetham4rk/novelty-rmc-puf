// ============================================================================
// File: sim/tb_equivalence.v
// Project: Basys3 Novelty RMC PUF (novelty_project)
// Description: Comprehensive Directed and Randomized Cycle-Accurate Verification
//              Testbench for Independent RTL vs Python Model Equivalence:
//              - Evaluates K=2, K=3, and K=4 configurations
//              - Directed boundary wrap-around tests (underflow & overflow on Sx, Sy)
//              - Verifies all four multi-bit jump instructions (-2, -1, +1, +2)
//              - Verifies inter-round coordinate swapping (Sx <-> Sy)
//              - Verifies dynamic circular challenge rotation C_rec(k)
//              - Logs step-by-step trace to reports/rtl_sim_trace.txt
// ============================================================================

`timescale 1ns / 1ps

module tb_equivalence;

    parameter N = 64;
    parameter MX = 64;
    parameter MY = 64;
    parameter WX = 6;
    parameter WY = 6;
    parameter STATE_WIDTH = 12;
    parameter CLK_PERIOD = 10;

    reg                    clk;
    reg                    rst_n;
    reg                    start;
    reg  [N-1:0]           challenge_in;
    reg  [1:0]             round_cfg;
    wire                   done;
    wire                   resp_bit;
    wire [STATE_WIDTH-1:0] final_state;
    wire [N-1:0]           rir_last;
    wire [WX-1:0]          debug_state_x;
    wire [WY-1:0]          debug_state_y;
    wire [2:0]             debug_current_round;
    wire [5:0]             debug_step_count;

    rmc_puf_top #(
        .N(N),
        .MX(MX),
        .MY(MY),
        .WX(WX),
        .WY(WY),
        .STATE_WIDTH(STATE_WIDTH),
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

    integer f_out;
    integer test_idx;
    reg [63:0] test_chals[0:11];
    integer test_k[0:11];

    // Monitor internal step transitions during active walk
    always @(posedge clk) begin
        if (rst_n && dut.current_state == 4'd1) begin // ST_TRIGGER_APUF
            $fdisplay(f_out, "ROUND_LAUNCH,R=%0d,CHAL=0x%016X",
                      dut.round_idx, dut.active_challenge);
        end
        if (rst_n && dut.current_state == 4'd3) begin // ST_LOAD_RIR
            $fdisplay(f_out, "ROUND_RIR,R=%0d,RIR=0x%016X",
                      dut.round_idx, dut.rir_reg);
        end
        if (rst_n && dut.current_state == 4'd4) begin // ST_ROT_COORDS
            $fdisplay(f_out, "SWAP,R=%0d,PRE_SX=%0d,PRE_SY=%0d",
                      dut.round_idx, dut.curr_state_x, dut.curr_state_y);
        end
        if (rst_n && dut.current_state == 4'd5) begin // ST_WALK_STEP
            $fdisplay(f_out, "STEP,R=%0d,T=%0d,PX=%0d,PY=%0d,SX=%0d,SY=%0d",
                      dut.round_idx, dut.step_idx, dut.pair_x, dut.pair_y,
                      dut.curr_state_x, dut.curr_state_y);
        end
    end

    initial begin
        // Directed Test Cases:
        // Case 0: Boundary test underflow (Sx=0, Sy=0) -> K=2
        test_chals[0] = 64'h0000_0000_0000_0000; test_k[0] = 2;
        // Case 1: Boundary test overflow (Sx=63, Sy=63) -> K=2
        test_chals[1] = 64'h0000_0000_0000_0FFF; test_k[1] = 2;
        // Case 2: Multi-round coordinate swap test -> K=3
        test_chals[2] = 64'hA5A5_5A5A_0123_4567; test_k[2] = 3;
        // Case 3: Alternating bit pattern -> K=4
        test_chals[3] = 64'h5555_5555_5555_5555; test_k[3] = 4;
        // Case 4: Inverted alternating bit pattern -> K=4
        test_chals[4] = 64'hAAAA_AAAA_AAAA_AAAA; test_k[4] = 4;
        // Case 5: Directed jump directives test -> K=2
        test_chals[5] = 64'hFEDC_BA98_7654_3210; test_k[5] = 2;
        // Case 6: Directed rotation test -> K=3
        test_chals[6] = 64'h1357_9BDF_0246_8ACE; test_k[6] = 3;
        // Cases 7-11: Randomized challenges across K=2, 3, 4
        test_chals[7]  = 64'h3CA5_89B2_47F1_90E3; test_k[7]  = 2;
        test_chals[8]  = 64'h8F14_9A2B_5C3D_7E01; test_k[8]  = 3;
        test_chals[9]  = 64'hE3B1_704F_A892_1D6C; test_k[9]  = 4;
        test_chals[10] = 64'h9447_ADBB_4313_EEB6; test_k[10] = 4;
        test_chals[11] = 64'h7C8B_9A0E_F123_4567; test_k[11] = 4;

        f_out = $fopen("reports/rtl_sim_trace.txt", "w");
        if (!f_out) begin
            $display("[ERROR] Could not open reports/rtl_sim_trace.txt");
            $finish;
        end

        clk          = 1'b0;
        rst_n        = 1'b0;
        start        = 1'b0;
        challenge_in = 64'd0;
        round_cfg    = 2'b10;

        #(CLK_PERIOD * 5);
        rst_n = 1'b1;
        #(CLK_PERIOD * 5);

        // Run verification across all 12 test cases
        for (test_idx = 0; test_idx < 12; test_idx = test_idx + 1) begin
            case (test_k[test_idx])
                2: round_cfg = 2'b00;
                3: round_cfg = 2'b01;
                4: round_cfg = 2'b10;
            endcase

            challenge_in = test_chals[test_idx];
            $fdisplay(f_out, "START_EVAL,K=%0d,CHAL=0x%016X,INIT_SX=%0d,INIT_SY=%0d",
                      test_k[test_idx], challenge_in, challenge_in[5:0], challenge_in[11:6]);

            #(CLK_PERIOD);
            start = 1'b1;
            #(CLK_PERIOD);
            start = 1'b0;

            @(posedge done);
            $fdisplay(f_out, "EVAL_RESULT,K=%0d,CHAL=0x%016X,FINAL_SX=%0d,FINAL_SY=%0d,STATE=%0d,RESP=%0d,RIR_LAST=0x%016X",
                      test_k[test_idx], challenge_in, final_state[5:0], final_state[11:6], final_state, resp_bit, rir_last);
            $display("[SIM] Test %2d (K=%0d): Chal=0x%016X -> (Sx=%0d, Sy=%0d, Resp=%0d)",
                     test_idx, test_k[test_idx], challenge_in, final_state[5:0], final_state[11:6], resp_bit);
            #(CLK_PERIOD * 3);
        end

        $fclose(f_out);
        $display("[SIM] All 12 equivalence traces successfully written to reports/rtl_sim_trace.txt");
        #(CLK_PERIOD * 5);
        $finish;
    end

endmodule
