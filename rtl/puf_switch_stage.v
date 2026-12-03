// ============================================================================
// File: rtl/puf_switch_stage.v
// Project: RMC PUF Implementation on Basys-3 (Artix-7)
// Description: Physical 2x2 Switch Stage for Arbiter PUF.
//              Routes two symmetric delay lines (in0, in1) to (out0, out1)
//              based on challenge bit C:
//                C = 0 (parallel): out0 = in0, out1 = in1
//                C = 1 (crossed) : out0 = in1, out1 = in0
//              Uses Xilinx LUT3 primitives with explicit INIT values and
//              DONT_TOUCH attributes to prevent synthesis logic optimization,
//              ensuring strict physical delay symmetry on Artix-7.
// ============================================================================

`timescale 1ns / 1ps

module puf_switch_stage #(
    parameter STAGE_ID = 0
)(
    input  wire in0,
    input  wire in1,
    input  wire sel,      // Challenge bit for this stage
    output wire out0,
    output wire out1
);

`ifdef SYNTHESIS_XILINX
    // Physical LUT3 instantiation for Xilinx 7-Series (Artix-7 XC7A35T)
    // out0: sel ? in1 : in0
    // I0 = in0, I1 = in1, I2 = sel -> INIT = 8'hCA
    (* DONT_TOUCH = "TRUE", KEEP = "TRUE", S = "TRUE" *)
    LUT3 #(
        .INIT(8'hCA)
    ) lut_mux0 (
        .O(out0),
        .I0(in0),
        .I1(in1),
        .I2(sel)
    );

    // out1: sel ? in0 : in1
    // I0 = in0, I1 = in1, I2 = sel -> INIT = 8'hAC
    (* DONT_TOUCH = "TRUE", KEEP = "TRUE", S = "TRUE" *)
    LUT3 #(
        .INIT(8'hAC)
    ) lut_mux1 (
        .O(out1),
        .I0(in0),
        .I1(in1),
        .I2(sel)
    );

`else
    // Behavioral model with synthesis attributes to preserve nets
    // during standard Vivado synthesis and behavioral simulation.
    `ifdef SIM_DELAYS
        // Inject microscopic deterministic picosecond delay variations per stage
        // simulating physical manufacturing process variations (MPV)
        wire #(0.120 + ((STAGE_ID * 7) % 19) * 0.004) mux0_net = sel ? in1 : in0;
        wire #(0.122 - ((STAGE_ID * 11) % 17) * 0.004) mux1_net = sel ? in0 : in1;
    `else
        (* DONT_TOUCH = "TRUE", KEEP = "TRUE" *)
        wire mux0_net = sel ? in1 : in0;

        (* DONT_TOUCH = "TRUE", KEEP = "TRUE" *)
        wire mux1_net = sel ? in0 : in1;
    `endif

    assign out0 = mux0_net;
    assign out1 = mux1_net;
`endif

endmodule
