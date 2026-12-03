// ============================================================================
// File: rtl/uart_tx.v
// Project: RMC PUF Implementation on Basys-3 (Artix-7)
// Description: Parameterized UART Transmitter (Default 115200 baud at 100 MHz).
// ============================================================================

`timescale 1ns / 1ps

module uart_tx #(
    parameter CLKS_PER_BIT = 868 // 100,000,000 / 115,200 = 868.05
)(
    input  wire       clk,
    input  wire       rst_n,
    input  wire       tx_start,
    input  wire [7:0] tx_byte,
    output reg        tx_active,
    output reg        tx_serial,
    output reg        tx_done
);

    localparam S_IDLE         = 3'd0;
    localparam S_START_BIT    = 3'd1;
    localparam S_DATA_BITS    = 3'd2;
    localparam S_STOP_BIT     = 3'd3;
    localparam S_CLEANUP      = 3'd4;

    reg [2:0]  state;
    reg [15:0] clk_count;
    reg [2:0]  bit_index;
    reg [7:0]  tx_data;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state     <= S_IDLE;
            clk_count <= 16'd0;
            bit_index <= 3'd0;
            tx_data   <= 8'd0;
            tx_serial <= 1'b1; // Idle line is high
            tx_active <= 1'b0;
            tx_done   <= 1'b0;
        end else begin
            tx_done <= 1'b0;

            case (state)
                S_IDLE: begin
                    tx_serial <= 1'b1;
                    tx_active <= 1'b0;
                    clk_count <= 16'd0;
                    bit_index <= 3'd0;
                    if (tx_start) begin
                        tx_data   <= tx_byte;
                        tx_active <= 1'b1;
                        state     <= S_START_BIT;
                    end
                end

                S_START_BIT: begin
                    tx_serial <= 1'b0; // Start bit is low
                    if (clk_count < CLKS_PER_BIT - 1) begin
                        clk_count <= clk_count + 1'b1;
                    end else begin
                        clk_count <= 16'd0;
                        state     <= S_DATA_BITS;
                    end
                end

                S_DATA_BITS: begin
                    tx_serial <= tx_data[bit_index];
                    if (clk_count < CLKS_PER_BIT - 1) begin
                        clk_count <= clk_count + 1'b1;
                    end else begin
                        clk_count <= 16'd0;
                        if (bit_index < 3'd7) begin
                            bit_index <= bit_index + 1'b1;
                        end else begin
                            bit_index <= 3'd0;
                            state     <= S_STOP_BIT;
                        end
                    end
                end

                S_STOP_BIT: begin
                    tx_serial <= 1'b1; // Stop bit is high
                    if (clk_count < CLKS_PER_BIT - 1) begin
                        clk_count <= clk_count + 1'b1;
                    end else begin
                        tx_done   <= 1'b1;
                        clk_count <= 16'd0;
                        state     <= S_CLEANUP;
                    end
                end

                S_CLEANUP: begin
                    tx_active <= 1'b0;
                    state     <= S_IDLE;
                end

                default: state <= S_IDLE;
            endcase
        end
    end

endmodule
