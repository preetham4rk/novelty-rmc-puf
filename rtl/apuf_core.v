// ============================================================================
// File: rtl/apuf_core.v
// Project: RMC PUF Implementation on Basys-3 (Artix-7)
// Description: Core N-Stage APUF with intermediate response harvesting.
//              Contains N symmetric 2x2 switch stages and N distributed
//              arbiters (N-1 interstage arbiters + 1 terminal arbiter),
//              producing an N-bit intermediate response vector Rir[N-1:0].
// ============================================================================

`timescale 1ns / 1ps
module apuf_core #(
    parameter N = 64,               // Number of stages (32, 64, or 128)
    parameter SETTLE_CYCLES = 16    // Clock cycles to allow propagation & latch
)(
    input  wire         clk,         // System clock (100 MHz)
    input  wire         rst_n,       // Active-low asynchronous reset (posedge clk or negedge rst_n)
    input  wire         trigger,     // Start PUF evaluation pulse
    input  wire [N-1:0] challenge,   // N-bit challenge vector
    output reg  [N-1:0] rir_out,     // N-bit intermediate response vector
    output reg          rir_ready,   // High when Rir vector is stable and valid
    output reg          busy         // Core is busy executing race
);

    // Internal launch and reset signals for physical delay rails
    reg puf_rst;
    reg launch_pulse;
    reg [4:0] settle_cnt;

    // ------------------------------------------------------------------------
    // Physical Delay Lines:
    // Stages 0 to N-2 propagate to the next stage.
    // Stage N-1 terminates into its internal arbiter flip-flop.
    // ------------------------------------------------------------------------
    (* CLOCK_DEDICATED_ROUTE = "FALSE", DONT_TOUCH = "TRUE", KEEP = "TRUE" *)
    wire [N-1:0] rail0;
    (* CLOCK_DEDICATED_ROUTE = "FALSE", DONT_TOUCH = "TRUE", KEEP = "TRUE" *)
    wire [N-1:0] rail1;

    // Asynchronous intermediate responses from each stage slice
    wire [N-1:0] rir_raw;

    // Drive the head of both rails simultaneously on launch
    assign rail0[0] = launch_pulse;
    assign rail1[0] = launch_pulse;

    // Instantiate N stages
    genvar i;
    generate
        for (i = 0; i < N; i = i + 1) begin : gen_puf_stages
            wire stage_out0;
            wire stage_out1;

            if (i < N - 1) begin : gen_interstage_conn
                assign rail0[i+1] = stage_out0;
                assign rail1[i+1] = stage_out1;
            end

            apuf_stage_slice #(
                .STAGE_ID(i)
            ) u_stage (
                .in0(rail0[i]),
                .in1(rail1[i]),
                .challenge(challenge[i]),
                .puf_rst(puf_rst),
                .out0(stage_out0),
                .out1(stage_out1),
                .rir_bit(rir_raw[i])
            );
        end
    endgenerate

    // ------------------------------------------------------------------------
    // FSM to control launch pulse, settling guard-band, and synchronous sampling.
    // Timing Note: The intrinsic physical delay-line propagation time across
    // 64 switch stages is approximately 1.5 to 3.5 ns (~25 to 55 ps per stage).
    // SETTLE_CYCLES = 16 represents 160 ns of controller waiting time at 100 MHz.
    // This guard band ensures all transient ringing, race arbitrations, and
    // metastable settling complete reliably before synchronous register latching.
    // ------------------------------------------------------------------------
    localparam S_IDLE    = 2'd0;
    localparam S_PRE     = 2'd1;
    localparam S_RACE    = 2'd2;
    localparam S_CAPTURE = 2'd3;

    reg [1:0] state;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state        <= S_IDLE;
            puf_rst      <= 1'b1;
            launch_pulse <= 1'b0;
            settle_cnt   <= 5'd0;
            rir_out      <= {N{1'b0}};
            rir_ready    <= 1'b0;
            busy         <= 1'b0;
        end else begin
            rir_ready <= 1'b0;

            case (state)
                S_IDLE: begin
                    puf_rst      <= 1'b1;
                    launch_pulse <= 1'b0;
                    settle_cnt   <= 5'd0;
                    if (trigger) begin
                        busy    <= 1'b1;
                        puf_rst <= 1'b1; // Hold reset on arbiters
                        state   <= S_PRE;
                    end else begin
                        busy    <= 1'b0;
                    end
                end

                S_PRE: begin
                    // Release reset before launching pulse
                    puf_rst      <= 1'b0;
                    settle_cnt   <= settle_cnt + 1'b1;
                    if (settle_cnt >= 5'd2) begin
                        launch_pulse <= 1'b1; // Launch rising edge on both rails
                        settle_cnt   <= 5'd0;
                        state        <= S_RACE;
                    end
                end

                S_RACE: begin
                    settle_cnt <= settle_cnt + 1'b1;
                    if (settle_cnt >= (SETTLE_CYCLES - 1)) begin
                        // Propagation through physical PUF is fully settled
                        state <= S_CAPTURE;
                    end
                end

                S_CAPTURE: begin
                    // Latch raw responses into synchronous system register
                    rir_out      <= rir_raw;
                    rir_ready    <= 1'b1;
                    busy         <= 1'b0;
                    launch_pulse <= 1'b0;
                    puf_rst      <= 1'b1; // Pre-clear for next cycle
                    state        <= S_IDLE;
                end

                default: state <= S_IDLE;
            endcase
        end
    end

endmodule
