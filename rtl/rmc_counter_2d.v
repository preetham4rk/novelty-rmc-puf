// ============================================================================
// File: rtl/rmc_counter_2d.v
// Project: Basys3 Novelty RMC PUF (novelty_project)
// Description: Two-dimensional toroidal Markov state space counter with
//              inter-round coordinate permutation and multi-bit jump dynamics:
//              [Novelty 1] Multi-Bit Jump Steps:
//                  Takes 2-bit directive pairs to execute jumps in {-2, -1, +1, +2} mod 64.
//                  2'b11 -> +2
//                  2'b10 -> +1
//                  2'b01 -> -1
//                  2'b00 -> -2
//              [Novelty 2] 2-D Toroidal Grid State Space (Sx, Sy):
//                  Two-dimensional toroidal Markov state space [0, Mx-1] x [0, My-1]
//                  with inter-round coordinate permutation (Sx <-> Sy) at round boundaries.
//                  2-D Spatial Partitioning Quantization: R = Sx[MSB] ^ Sy[MSB].
// ============================================================================

`timescale 1ns / 1ps

module rmc_counter_2d #(
    parameter MX = 64,                    // Grid width (X-dimension): 64 for 64x64 torus
    parameter MY = 64,                    // Grid height (Y-dimension): 64 for 64x64 torus
    parameter WX = 6,                     // clog2(MX), 6 for MX=64
    parameter WY = 6,                     // clog2(MY), 6 for MY=64
    parameter STATE_WIDTH = 12            // WX + WY = 12 for 64x64 = 4096 states
)(
    input  wire                   clk,
    input  wire                   rst_n,
    input  wire                   load_init,     // Synchronous load of initial state
    input  wire [WX-1:0]          s_start_x,     // Initial X state
    input  wire [WY-1:0]          s_start_y,     // Initial Y state
    input  wire                   step_en,       // Enable random walk transition
    input  wire [1:0]             step_pair_x,   // 2-bit directive pair for X jump
    input  wire [1:0]             step_pair_y,   // 2-bit directive pair for Y jump
    input  wire                   rotate_coords, // Coordinate rotation between rounds (Sx <-> Sy)
    output reg  [WX-1:0]          state_x,       // Current X state
    output reg  [WY-1:0]          state_y,       // Current Y state
    output wire [STATE_WIDTH-1:0] state,         // Composite 2-D state {state_y, state_x}
    output wire                   resp_2d_bit    // 2-D Toroidal quantized response
);

    // ------------------------------------------------------------------------
    // Elaboration-Time Architecture Constraints Validation
    // ------------------------------------------------------------------------
    initial begin
        if (MX != 64 || MY != 64) begin
            $fatal(1, "Config Error: rmc_counter_2d is strictly designed for 64x64 Torus (MX=64, MY=64)");
        end
        if (WX != WY) begin
            $fatal(1, "Config Error: Coordinate bit widths WX (%0d) and WY (%0d) must be equal for inter-round coordinate permutation", WX, WY);
        end
        if (STATE_WIDTH != (WX + WY)) begin
            $fatal(1, "Config Error: STATE_WIDTH (%0d) must equal WX (%0d) + WY (%0d)", STATE_WIDTH, WX, WY);
        end
    end

    // ------------------------------------------------------------------------
    // Multi-Bit Jump Computation Logic (Novelty 1)
    // Computes delta in {-2, -1, +1, +2}
    // ------------------------------------------------------------------------
    reg [WX-1:0] delta_x;
    reg [WY-1:0] delta_y;

    always @(*) begin
        case (step_pair_x)
            2'b11: delta_x = {{(WX-2){1'b0}}, 2'd2};        // +2
            2'b10: delta_x = {{(WX-1){1'b0}}, 1'd1};        // +1
            2'b01: delta_x = {WX{1'b1}};                     // -1 (two's complement)
            2'b00: delta_x = {{WX-2{1'b1}}, 2'b10};          // -2 (two's complement)
            default: delta_x = {{(WX-1){1'b0}}, 1'd1};
        endcase

        case (step_pair_y)
            2'b11: delta_y = {{(WY-2){1'b0}}, 2'd2};        // +2
            2'b10: delta_y = {{(WY-1){1'b0}}, 1'd1};        // +1
            2'b01: delta_y = {WY{1'b1}};                     // -1 (two's complement)
            2'b00: delta_y = {{WY-2{1'b1}}, 2'b10};          // -2 (two's complement)
            default: delta_y = {{(WY-1){1'b0}}, 1'd1};
        endcase
    end

    // ------------------------------------------------------------------------
    // 2-D Toroidal State Register Update Logic (Novelty 2)
    // Design Constraint: MX and MY are restricted to power-of-two dimensions
    // (MX = 2^WX = 64, MY = 2^WY = 64 for 4,096 total states).
    // Under this constraint, fixed-width unsigned addition of two's-complement
    // delta values naturally, deterministically, and with zero logic delay wraps:
    //   - Boundary jump from 0  with delta -2 wraps to 62 (0 - 2 mod 64 = 62)
    //   - Boundary jump from 0  with delta -1 wraps to 63 (0 - 1 mod 64 = 63)
    //   - Boundary jump from 63 with delta +1 wraps to 0  (63 + 1 mod 64 = 0)
    //   - Boundary jump from 63 with delta +2 wraps to 1  (63 + 2 mod 64 = 1)
    // ------------------------------------------------------------------------
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state_x <= {WX{1'b0}};
            state_y <= {WY{1'b0}};
        end else if (load_init) begin
            state_x <= s_start_x;
            state_y <= s_start_y;
        end else if (rotate_coords) begin
            // Inter-round coordinate permutation between rounds (Sx <-> Sy)
            // If WX == WY, direct swap. If rectangular, resize accordingly.
            state_x <= state_y[WX-1:0];
            state_y <= state_x[WY-1:0];
        end else if (step_en) begin
            // Simultaneous 2-D multi-bit jump with modulo-64 toroidal wrap-around
            state_x <= state_x + delta_x;
            state_y <= state_y + delta_y;
        end
    end

    // Composite state vector
    assign state = {state_y, state_x};

    // ------------------------------------------------------------------------
    // 2-D Torus Spatial Partitioning Quantization (Equation 18 extended to 2D)
    // Divides the 2-D torus into 4 equal area quadrants with 50% probability:
    //   Quadrant (0,0): Sx[MSB]=0, Sy[MSB]=0 -> 0
    //   Quadrant (0,1): Sx[MSB]=0, Sy[MSB]=1 -> 1
    //   Quadrant (1,0): Sx[MSB]=1, Sy[MSB]=0 -> 1
    //   Quadrant (1,1): Sx[MSB]=1, Sy[MSB]=1 -> 0
    // ------------------------------------------------------------------------
    assign resp_2d_bit = state_x[WX-1] ^ state_y[WY-1];

endmodule
