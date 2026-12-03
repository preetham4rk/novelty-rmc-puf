// ============================================================================
// File: rtl/rmc_puf_top.v
// Project: Basys3 Novelty RMC PUF (novelty_project)
// Description: Upgraded Top-Level RMC PUF Module incorporating 3 Major Novelties:
//              [Novelty 1] Multi-Bit Jump Steps in Markov Random Walk:
//                  Counter executes dynamic jumps in {-2, -1, +1, +2} mod M
//                  driven by 2-bit directive pairs from dual-axis shift buffer.
//              [Novelty 2] 2-D Toroidal Grid State Space (Sx, Sy):
//                  Two-dimensional toroidal Markov state space [0, Mx-1] x [0, My-1]
//                  with inter-round coordinate permutation (Sx <-> Sy) at round boundaries.
//                  2-D Spatial Partitioning Quantization: R = Sx[MSB] ^ Sy[MSB].
//              [Novelty 3] Configurable Multi-Round Recursive Feedback (K in {2, 3, 4}):
//                  Supports K in {2, 3, 4} rounds (default K = 4 rounds).
//                  Round k uses dynamically rotated challenge C_rec(k) = RotateLeft(Rir, k).
// ============================================================================

`timescale 1ns / 1ps

module rmc_puf_top #(
    parameter N = 64,                         // APUF stages (strictly N=64 master category)
    parameter MX = 64,                        // 2-D grid width (64 for 64x64 torus = 4096 states)
    parameter MY = 64,                        // 2-D grid height (64 for 64x64 torus = 4096 states)
    parameter WX = 6,                         // clog2(MX)
    parameter WY = 6,                         // clog2(MY)
    parameter STATE_WIDTH = 12,               // WX + WY = 12 bits (4096 states)
    parameter START_MODE = 1,                 // 0: Rir-derived, 1: Challenge-derived (default), 2: Fixed zero
    parameter DEFAULT_ROUNDS = 4,             // Novelty 3: K in {2, 3, 4} rounds (default K=4)
    parameter STEPS_PER_ROUND = 32            // Markov transition steps per round
)(
    input  wire                   clk,         // 100 MHz system clock
    input  wire                   rst_n,       // Active-low synchronous reset
    input  wire                   start,       // Pulse to initiate PUF evaluation
    input  wire [N-1:0]           challenge_in,// External N-bit challenge
    input  wire [1:0]             round_cfg,   // 00: K=2, 01: K=3, 10: K=4, 11: K=4 (default)
    output reg                    done,        // Evaluation complete strobe
    output reg                    resp_bit,    // 1-bit final response R (2-D quantized)
    output reg  [STATE_WIDTH-1:0] final_state, // Final terminal 2-D state {Sy, Sx}
    output reg  [N-1:0]           rir_last,    // Last round intermediate responses
    
    // Explicit debug observation ports for waveform inspection
    output wire [WX-1:0]          debug_state_x,
    output wire [WY-1:0]          debug_state_y,
    output wire [2:0]             debug_current_round,
    output wire [5:0]             debug_step_count
);

    // ------------------------------------------------------------------------
    // Elaboration-Time Architecture Constraints Validation
    // ------------------------------------------------------------------------
    initial begin
        if (STATE_WIDTH != (WX + WY)) begin
            $fatal(1, "Config Error: STATE_WIDTH (%0d) must equal WX (%0d) + WY (%0d)", STATE_WIDTH, WX, WY);
        end
        if (MX != 64 || MY != 64) begin
            $fatal(1, "Config Error: Novelty RMC-PUF strictly requires 64x64 Torus (MX=64, MY=64)");
        end
        if (WX != 6 || WY != 6) begin
            $fatal(1, "Config Error: Coordinate bit widths WX and WY must equal 6 for 64-state axes");
        end
        if (STEPS_PER_ROUND > 64) begin
            $fatal(1, "Config Error: STEPS_PER_ROUND (%0d) exceeds 6-bit step counter capacity", STEPS_PER_ROUND);
        end
        if (DEFAULT_ROUNDS < 2 || DEFAULT_ROUNDS > 4) begin
            $fatal(1, "Config Error: DEFAULT_ROUNDS (%0d) must be in {2, 3, 4}", DEFAULT_ROUNDS);
        end
    end

    // ------------------------------------------------------------------------
    // FSM State Encoding
    // ------------------------------------------------------------------------
    localparam ST_IDLE         = 4'd0;
    localparam ST_TRIGGER_APUF = 4'd1;
    localparam ST_WAIT_APUF    = 4'd2;
    localparam ST_LOAD_RIR     = 4'd3;
    localparam ST_ROT_COORDS   = 4'd4;
    localparam ST_WALK_STEP    = 4'd5;
    localparam ST_CHECK_ROUND  = 4'd6;
    localparam ST_QUANTIZE     = 4'd7;
    localparam ST_DONE         = 4'd8;

    reg [3:0] current_state, next_state;

    // Active round target determination based on round_cfg with DEFAULT_ROUNDS fallback
    reg [2:0] cfg_rounds;
    reg [2:0] latched_total_rounds;

    always @(*) begin
        case (round_cfg)
            2'b00:   cfg_rounds = 3'd2; // K=2 (baseline comparison mode)
            2'b01:   cfg_rounds = 3'd3; // K=3 (Novelty intermediate mode)
            2'b10:   cfg_rounds = 3'd4; // K=4 (Novelty default high-security mode)
            2'b11:   cfg_rounds = 3'd4; // K=4 (Robust alias mapping to default K=4)
            default: cfg_rounds = DEFAULT_ROUNDS[2:0];
        endcase
    end

    // Round and step counters
    reg [2:0] round_idx;
    reg [5:0] step_idx;

    // Registered Rir storage for pristine recursive feedback
    reg [N-1:0] rir_reg;

    // FSM control strobes
    reg apuf_trigger;
    reg load_counter_init;
    reg rotate_coords_pulse;
    reg step_en_pulse;
    reg buf_load_p;
    reg buf_shift_en;

    // Registered external challenge to guarantee input stability during active evaluations
    reg [N-1:0] challenge_reg;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            challenge_reg <= {N{1'b0}};
        else if (start && current_state == ST_IDLE)
            challenge_reg <= challenge_in;
    end

    // ------------------------------------------------------------------------
    // Challenge MUX: Latched External Challenge for Round 0, Recursive Feedback for Round > 0
    // ------------------------------------------------------------------------
    wire [N-1:0] c_recursive;
    wire [N-1:0] active_challenge = (round_idx == 3'd0) ? challenge_reg : c_recursive;

    // APUF core wires
    wire [N-1:0] apuf_rir_wire;
    wire         apuf_rir_ready;
    wire         apuf_busy;

    // Markov counter wires
    wire [WX-1:0]          curr_state_x;
    wire [WY-1:0]          curr_state_y;
    wire [STATE_WIDTH-1:0] curr_composite_state;
    wire                   curr_2d_resp;

    // Shift buffer wires
    wire [1:0] pair_x;
    wire [1:0] pair_y;

    // ------------------------------------------------------------------------
    // S_start selection
    // ------------------------------------------------------------------------
    reg [WX-1:0] s_start_x;
    reg [WY-1:0] s_start_y;
    always @(*) begin
        case (START_MODE)
            0: begin // Rir-derived from first round
                s_start_x = rir_reg[WX-1:0];
                s_start_y = rir_reg[WX+WY-1:WX];
            end
            1: begin // Challenge-derived (from latched challenge_reg)
                s_start_x = challenge_reg[WX-1:0];
                s_start_y = challenge_reg[WX+WY-1:WX];
            end
            2: begin // Fixed zero
                s_start_x = {WX{1'b0}};
                s_start_y = {WY{1'b0}};
            end
            default: begin
                s_start_x = rir_reg[WX-1:0];
                s_start_y = rir_reg[WX+WY-1:WX];
            end
        endcase
    end

    // ------------------------------------------------------------------------
    // 1. APUF Core Instance
    // ------------------------------------------------------------------------
    apuf_core #(
        .N(N),
        .SETTLE_CYCLES(16)
    ) u_apuf_core (
        .clk(clk),
        .rst_n(rst_n),
        .trigger(apuf_trigger),
        .challenge(active_challenge),
        .rir_out(apuf_rir_wire),
        .rir_ready(apuf_rir_ready),
        .busy(apuf_busy)
    );

    // ------------------------------------------------------------------------
    // 2. 2-D Toroidal Grid Markov State Counter (Novelty 1 & 2)
    // ------------------------------------------------------------------------
    rmc_counter_2d #(
        .MX(MX),
        .MY(MY),
        .WX(WX),
        .WY(WY),
        .STATE_WIDTH(STATE_WIDTH)
    ) u_markov_counter_2d (
        .clk(clk),
        .rst_n(rst_n),
        .load_init(load_counter_init),
        .s_start_x(s_start_x),
        .s_start_y(s_start_y),
        .step_en(step_en_pulse),
        .step_pair_x(pair_x),
        .step_pair_y(pair_y),
        .rotate_coords(rotate_coords_pulse),
        .state_x(curr_state_x),
        .state_y(curr_state_y),
        .state(curr_composite_state),
        .resp_2d_bit(curr_2d_resp)
    );

    // ------------------------------------------------------------------------
    // 3. 2-D Shift Buffer & Recursive Challenge Permuter (Novelty 1 & 3)
    // ------------------------------------------------------------------------
    rmc_shift_buffer_2d #(
        .N(N)
    ) u_shift_buffer_2d (
        .clk(clk),
        .rst_n(rst_n),
        .load_parallel(buf_load_p),
        .p_in(rir_reg),
        .shift_en(buf_shift_en),
        .round_idx(round_idx),
        .pair_out_x(pair_x),
        .pair_out_y(pair_y),
        .c_rec_out(c_recursive)
    );

    // ------------------------------------------------------------------------
    // Debug port assignments
    // ------------------------------------------------------------------------
    assign debug_state_x       = curr_state_x;
    assign debug_state_y       = curr_state_y;
    assign debug_current_round = round_idx;
    assign debug_step_count    = step_idx;

    // ------------------------------------------------------------------------
    // FSM State Register & Datapath Execution
    // ------------------------------------------------------------------------
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            current_state        <= ST_IDLE;
            round_idx            <= 3'd0;
            step_idx             <= 6'd0;
            latched_total_rounds <= DEFAULT_ROUNDS[2:0];
            rir_reg              <= {N{1'b0}};
            rir_last             <= {N{1'b0}};
            final_state          <= {STATE_WIDTH{1'b0}};
            resp_bit             <= 1'b0;
            done                 <= 1'b0;
        end else begin
            current_state <= next_state;
            done          <= 1'b0;

            case (current_state)
                ST_IDLE: begin
                    round_idx <= 3'd0;
                    step_idx  <= 6'd0;
                    if (start) begin
                        latched_total_rounds <= cfg_rounds;
                    end
                end

                ST_WAIT_APUF: begin
                    if (apuf_rir_ready) begin
                        rir_reg  <= apuf_rir_wire;
                        rir_last <= apuf_rir_wire;
                    end
                end

                ST_LOAD_RIR: begin
                    step_idx <= 6'd0;
                end

                ST_WALK_STEP: begin
                    step_idx <= step_idx + 1'b1;
                end

                ST_CHECK_ROUND: begin
                    round_idx <= round_idx + 1'b1;
                    step_idx  <= 6'd0;
                end

                ST_QUANTIZE: begin
                    final_state <= curr_composite_state;
                    resp_bit    <= curr_2d_resp;
                end

                ST_DONE: begin
                    done <= 1'b1;
                end
            endcase
        end
    end

    // ------------------------------------------------------------------------
    // FSM Next-State & Combinational Control Logic
    // ------------------------------------------------------------------------
    always @(*) begin
        next_state          = current_state;
        apuf_trigger        = 1'b0;
        load_counter_init   = 1'b0;
        rotate_coords_pulse = 1'b0;
        step_en_pulse       = 1'b0;
        buf_load_p          = 1'b0;
        buf_shift_en        = 1'b0;

        case (current_state)
            ST_IDLE: begin
                if (start)
                    next_state = ST_TRIGGER_APUF;
            end

            ST_TRIGGER_APUF: begin
                apuf_trigger = 1'b1;
                next_state   = ST_WAIT_APUF;
            end

            ST_WAIT_APUF: begin
                if (apuf_rir_ready)
                    next_state = ST_LOAD_RIR;
            end

            ST_LOAD_RIR: begin
                buf_load_p = 1'b1;
                if (round_idx == 3'd0) begin
                    load_counter_init = 1'b1;
                    next_state = ST_WALK_STEP;
                end else begin
                    // Between rounds, execute 2-D coordinate rotation (Novelty 2)
                    next_state = ST_ROT_COORDS;
                end
            end

            ST_ROT_COORDS: begin
                rotate_coords_pulse = 1'b1;
                next_state          = ST_WALK_STEP;
            end

            ST_WALK_STEP: begin
                step_en_pulse = 1'b1;
                buf_shift_en  = 1'b1;
                if (step_idx >= (STEPS_PER_ROUND - 1))
                    next_state = ST_CHECK_ROUND;
            end

            ST_CHECK_ROUND: begin
                if ((round_idx + 1'b1) >= latched_total_rounds)
                    next_state = ST_QUANTIZE;
                else
                    next_state = ST_TRIGGER_APUF;
            end

            ST_QUANTIZE: begin
                next_state = ST_DONE;
            end

            ST_DONE: begin
                next_state = ST_IDLE;
            end

            default: next_state = ST_IDLE;
        endcase
    end

endmodule
