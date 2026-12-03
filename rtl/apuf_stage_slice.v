// ============================================================================
// File: rtl/apuf_stage_slice.v
// Project: RMC PUF Implementation on Basys-3 (Artix-7)
// Description: APUF Stage Slice containing:
//              1) 2x2 Switch Stage (swaps/passes delay paths based on Challenge bit)
//              2) Distributed Interstage Arbiter (DFF) to capture transient
//                 delay difference between the two delay rails, producing
//                 intermediate response bit Rir[i].
// ============================================================================

`timescale 1ns / 1ps

module apuf_stage_slice #(
    parameter STAGE_ID = 0
)(
    input  wire in0,          // Delay rail 0 input
    input  wire in1,          // Delay rail 1 input
    input  wire challenge,    // Challenge bit C[i]
    input  wire puf_rst,      // Reset to clear arbiter DFF prior to trigger
    (* CLOCK_DEDICATED_ROUTE = "FALSE", DONT_TOUCH = "TRUE" *)
    output wire out0,
    (* CLOCK_DEDICATED_ROUTE = "FALSE", DONT_TOUCH = "TRUE" *)
    output wire out1,
    output wire rir_bit       // Latched intermediate response bit
);

    // ------------------------------------------------------------------------
    // 1. Switch Stage
    // ------------------------------------------------------------------------
    puf_switch_stage #(
        .STAGE_ID(STAGE_ID)
    ) u_switch (
        .in0(in0),
        .in1(in1),
        .sel(challenge),
        .out0(out0),
        .out1(out1)
    );

    // ------------------------------------------------------------------------
    // 2. Interstage Arbiter (DFF) with Stage Polarity Inversion:
    //    Alternating polarity across even and odd stages provides structural
    //    differential symmetry to mitigate fixed rail-to-rail routing bias:
    //      - Even stages (STAGE_ID % 2 == 0): CLK = out1, D = out0
    //      - Odd stages  (STAGE_ID % 2 == 1): CLK = out0, D = out1
    //    Note: Alternating polarity provides common-mode rejection intent;
    //    actual response uniformity is an empirical property that must be
    //    rigorously validated through measured physical silicon datasets.
    // ------------------------------------------------------------------------
    (* DONT_TOUCH = "TRUE" *)
    reg arb_q;

    generate
        if (STAGE_ID % 2 == 0) begin : gen_even_arb
            always @(posedge out1 or posedge puf_rst) begin
                if (puf_rst)
                    arb_q <= 1'b0;
                else
                    arb_q <= out0;
            end
        end else begin : gen_odd_arb
            always @(posedge out0 or posedge puf_rst) begin
                if (puf_rst)
                    arb_q <= 1'b0;
                else
                    arb_q <= out1;
            end
        end
    endgenerate

    assign rir_bit = arb_q;

endmodule
