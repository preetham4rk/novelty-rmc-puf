// ============================================================================
// File: rtl/uart_rx.v
// Project: RMC PUF Implementation on Basys-3 (Artix-7)
// Description: Parameterized UART Receiver (Default 115200 baud at 100 MHz).
// ============================================================================

`timescale 1ns / 1ps

module uart_rx #(
    parameter CLKS_PER_BIT = 868 // 100,000,000 / 115,200 = 868.05
)(
    input  wire       clk,
    input  wire       rst_n,
    input  wire       rx_serial,
    output reg        rx_done,
    output reg  [7:0] rx_byte
);

    localparam S_IDLE         = 3'd0;
    localparam S_START_BIT    = 3'd1;
    localparam S_DATA_BITS    = 3'd2;
    localparam S_STOP_BIT     = 3'd3;
    localparam S_CLEANUP      = 3'd4;

    reg [2:0]  state;
    reg [15:0] clk_count;
    reg [2:0]  bit_index;
    reg [7:0]  rx_data;

    // Double-register rx_serial to prevent metastability
    reg rx_sync1, rx_sync2;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rx_sync1 <= 1'b1;
            rx_sync2 <= 1'b1;
        end else begin
            rx_sync1 <= rx_serial;
            rx_sync2 <= rx_sync1;
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state     <= S_IDLE;
            clk_count <= 16'd0;
            bit_index <= 3'd0;
            rx_data   <= 8'd0;
            rx_byte   <= 8'd0;
            rx_done   <= 1'b0;
        end else begin
            rx_done <= 1'b0;

            case (state)
                S_IDLE: begin
                    clk_count <= 16'd0;
                    bit_index <= 3'd0;
                    if (rx_sync2 == 1'b0) // Detected falling edge (Start bit)
                        state <= S_START_BIT;
                end

                S_START_BIT: begin
                    // Sample at the middle of the start bit
                    if (clk_count == (CLKS_PER_BIT - 1) / 2) begin
                        if (rx_sync2 == 1'b0) begin
                            clk_count <= 16'd0;
                            state     <= S_DATA_BITS;
                        end else begin
                            state     <= S_IDLE; // False start
                        end
                    end else begin
                        clk_count <= clk_count + 1'b1;
                    end
                end

                S_DATA_BITS: begin
                    if (clk_count < CLKS_PER_BIT - 1) begin
                        clk_count <= clk_count + 1'b1;
                    end else begin
                        clk_count          <= 16'd0;
                        rx_data[bit_index] <= rx_sync2;
                        if (bit_index < 3'd7) begin
                            bit_index <= bit_index + 1'b1;
                        end else begin
                            bit_index <= 3'd0;
                            state     <= S_STOP_BIT;
                        end
                    end
                end

                S_STOP_BIT: begin
                    if (clk_count < CLKS_PER_BIT - 1) begin
                        clk_count <= clk_count + 1'b1;
                    end else begin
                        rx_byte   <= rx_data;
                        rx_done   <= 1'b1;
                        clk_count <= 16'd0;
                        state     <= S_CLEANUP;
                    end
                end

                S_CLEANUP: begin
                    state <= S_IDLE;
                end

                default: state <= S_IDLE;
            endcase
        end
    end

endmodule
