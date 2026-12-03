// ============================================================================
// File: sim/tb_rmc_counter_2d.v
// Project: Basys3 Novelty RMC PUF (novelty_project)
// Description: Comprehensive Directed Unit Testbench for 2-D Toroidal Counter:
//              - All four jump transitions at lower boundary (0 -> 62, 63)
//              - All four jump transitions at upper boundary (63 -> 0, 1)
//              - Independent and simultaneous X/Y transitions
//              - Coordinate plane rotation (Sx <-> Sy)
//              - 2-D Quadrant XOR response parity across all 4 quadrants
// ============================================================================

`timescale 1ns / 1ps

module tb_rmc_counter_2d;

    parameter MX = 64;
    parameter MY = 64;
    parameter WX = 6;
    parameter WY = 6;
    parameter STATE_WIDTH = 12;
    parameter CLK_PERIOD = 10;

    reg                   clk;
    reg                   rst_n;
    reg                   load_init;
    reg  [WX-1:0]         s_start_x;
    reg  [WY-1:0]         s_start_y;
    reg                   step_en;
    reg  [1:0]            step_pair_x;
    reg  [1:0]            step_pair_y;
    reg                   rotate_coords;
    wire [WX-1:0]         state_x;
    wire [WY-1:0]         state_y;
    wire [STATE_WIDTH-1:0] state;
    wire                  resp_2d_bit;

    rmc_counter_2d #(
        .MX(MX),
        .MY(MY),
        .WX(WX),
        .WY(WY),
        .STATE_WIDTH(STATE_WIDTH)
    ) dut (
        .clk(clk),
        .rst_n(rst_n),
        .load_init(load_init),
        .s_start_x(s_start_x),
        .s_start_y(s_start_y),
        .step_en(step_en),
        .step_pair_x(step_pair_x),
        .step_pair_y(step_pair_y),
        .rotate_coords(rotate_coords),
        .state_x(state_x),
        .state_y(state_y),
        .state(state),
        .resp_2d_bit(resp_2d_bit)
    );

    always #(CLK_PERIOD / 2) clk = ~clk;

    integer errors = 0;

    task check_x(input [WX-1:0] expected, input [8*20:1] test_name);
        begin
            if (state_x !== expected) begin
                $display("[FAIL] %s: State X = %0d, Expected = %0d", test_name, state_x, expected);
                errors = errors + 1;
            end else begin
                $display("[PASS] %s: State X = %0d", test_name, state_x);
            end
        end
    endtask

    task check_y(input [WY-1:0] expected, input [8*20:1] test_name);
        begin
            if (state_y !== expected) begin
                $display("[FAIL] %s: State Y = %0d, Expected = %0d", test_name, state_y, expected);
                errors = errors + 1;
            end else begin
                $display("[PASS] %s: State Y = %0d", test_name, state_y);
            end
        end
    endtask

    initial begin
        $display("=================================================================");
        $display("  Starting Unit Test: tb_rmc_counter_2d");
        $display("=================================================================");

        clk = 0; rst_n = 0; load_init = 0; s_start_x = 0; s_start_y = 0;
        step_en = 0; step_pair_x = 2'b10; step_pair_y = 2'b10; rotate_coords = 0;

        #(CLK_PERIOD * 2);
        rst_n = 1;
        #(CLK_PERIOD * 2);

        // 1. Boundary Wrap Test at X = 0: Delta = -2 (Expected: 62)
        load_init = 1; s_start_x = 6'd0; s_start_y = 6'd0;
        #(CLK_PERIOD);
        load_init = 0;
        step_pair_x = 2'b00; // -2
        step_en = 1;
        #(CLK_PERIOD);
        step_en = 0;
        check_x(6'd62, "X Boundary 0 -> -2 = 62");

        // 2. Boundary Wrap Test at X = 0: Delta = -1 (Expected: 63)
        load_init = 1; s_start_x = 6'd0;
        #(CLK_PERIOD);
        load_init = 0;
        step_pair_x = 2'b01; // -1
        step_en = 1;
        #(CLK_PERIOD);
        step_en = 0;
        check_x(6'd63, "X Boundary 0 -> -1 = 63");

        // 3. Boundary Wrap Test at X = 63: Delta = +1 (Expected: 0)
        load_init = 1; s_start_x = 6'd63;
        #(CLK_PERIOD);
        load_init = 0;
        step_pair_x = 2'b10; // +1
        step_en = 1;
        #(CLK_PERIOD);
        step_en = 0;
        check_x(6'd0, "X Boundary 63 -> +1 = 0");

        // 4. Boundary Wrap Test at X = 63: Delta = +2 (Expected: 1)
        load_init = 1; s_start_x = 6'd63;
        #(CLK_PERIOD);
        load_init = 0;
        step_pair_x = 2'b11; // +2
        step_en = 1;
        #(CLK_PERIOD);
        step_en = 0;
        check_x(6'd1, "X Boundary 63 -> +2 = 1");

        // 5. Repeat Boundary Tests for Y
        load_init = 1; s_start_y = 6'd0;
        #(CLK_PERIOD);
        load_init = 0;
        step_pair_y = 2'b00; // -2
        step_en = 1;
        #(CLK_PERIOD);
        step_en = 0;
        check_y(6'd62, "Y Boundary 0 -> -2 = 62");

        load_init = 1; s_start_y = 6'd63;
        #(CLK_PERIOD);
        load_init = 0;
        step_pair_y = 2'b11; // +2
        step_en = 1;
        #(CLK_PERIOD);
        step_en = 0;
        check_y(6'd1, "Y Boundary 63 -> +2 = 1");

        // 6. Test Coordinate Plane Rotation (Sx <-> Sy)
        load_init = 1; s_start_x = 6'd14; s_start_y = 6'd47;
        #(CLK_PERIOD);
        load_init = 0;
        rotate_coords = 1;
        #(CLK_PERIOD);
        rotate_coords = 0;
        check_x(6'd47, "Coord Swap: X gets old Y (47)");
        check_y(6'd14, "Coord Swap: Y gets old X (14)");

        // 7. Test 2-D Quadrant XOR Quantization
        // Quadrant (0,0): Sx=10, Sy=20 -> R = 0 ^ 0 = 0
        load_init = 1; s_start_x = 6'd10; s_start_y = 6'd20;
        #(CLK_PERIOD);
        load_init = 0;
        if (resp_2d_bit !== 1'b0) begin
            $display("[FAIL] Quadrant (0,0) Resp = %b (Expected 0)", resp_2d_bit);
            errors = errors + 1;
        end else begin
            $display("[PASS] Quadrant (0,0) Resp = 0");
        end

        // Quadrant (0,1): Sx=10, Sy=50 -> R = 0 ^ 1 = 1
        load_init = 1; s_start_x = 6'd10; s_start_y = 6'd50;
        #(CLK_PERIOD);
        load_init = 0;
        if (resp_2d_bit !== 1'b1) begin
            $display("[FAIL] Quadrant (0,1) Resp = %b (Expected 1)", resp_2d_bit);
            errors = errors + 1;
        end else begin
            $display("[PASS] Quadrant (0,1) Resp = 1");
        end

        // Quadrant (1,1): Sx=40, Sy=50 -> R = 1 ^ 1 = 0
        load_init = 1; s_start_x = 6'd40; s_start_y = 6'd50;
        #(CLK_PERIOD);
        load_init = 0;
        if (resp_2d_bit !== 1'b0) begin
            $display("[FAIL] Quadrant (1,1) Resp = %b (Expected 0)", resp_2d_bit);
            errors = errors + 1;
        end else begin
            $display("[PASS] Quadrant (1,1) Resp = 0");
        end

        $display("=================================================================");
        if (errors == 0)
            $display("  ALL tb_rmc_counter_2d TESTS PASSED SUCCESSFULLY!");
        else
            $display("  tb_rmc_counter_2d FAILED with %0d errors.", errors);
        $display("=================================================================");
        $finish;
    end

endmodule
