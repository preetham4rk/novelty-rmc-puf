// ============================================================================
// File: rtl/basys3_rmc_puf_uart_top.v
// Project: Basys3 Novelty RMC PUF (novelty_project)
// Description: Physical Top-Level Hardware Module for Digilent Basys-3 (XC7A35T):
//              - Integrates 3 Novelties:
//                  1. Multi-Bit Jumps in Markov Random Walk
//                  2. 2-D Toroidal Grid State Space (Sx, Sy)
//                  3. Configurable Multi-Round Recursive Feedback (K > 2)
//              - 100 MHz clock input (Pin W5)
//              - Center pushbutton reset (btnC Pin U18)
//              - USB-UART interface (RsRx Pin B18, RsTx Pin A18)
//              - 16 onboard status LEDs (Heartbeat, 2-D State Sx/Sy, Response, Status)
//              - 16 onboard slide switches (sw[1:0] configures rounds K in {2, 3, 4})
// ============================================================================

`timescale 1ns / 1ps

module basys3_rmc_puf_uart_top (
    input  wire        clk,        // Basys-3 onboard 100 MHz oscillator (Pin W5)
    input  wire        btnC,       // Center pushbutton (Reset, active high, Pin U18)
    input  wire        RsRx,       // USB-UART RX (Pin B18)
    output wire        RsTx,       // USB-UART TX (Pin A18)
    input  wire [15:0] sw,         // 16 onboard slide switches
    output wire [15:0] led         // 16 onboard LEDs
);

    localparam N = 64;
    localparam MX = 64;
    localparam MY = 64;
    localparam WX = 6;
    localparam WY = 6;
    localparam STATE_WIDTH = 12;
    localparam CLKS_PER_BIT = 868; // 100 MHz / 115200 baud

    // ------------------------------------------------------------------------
    // Reset Synchronizer & Debouncer
    // ------------------------------------------------------------------------
    reg [3:0] rst_shift = 4'b1111;
    always @(posedge clk) begin
        rst_shift <= {rst_shift[2:0], btnC};
    end
    wire rst_n = ~(rst_shift[3] | rst_shift[2]); // Active-low synchronized reset

    // ------------------------------------------------------------------------
    // 0.5s Heartbeat Blinker
    // ------------------------------------------------------------------------
    reg [25:0] blink_cnt = 26'd0;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            blink_cnt <= 26'd0;
        else
            blink_cnt <= blink_cnt + 1'b1;
    end
    wire heartbeat = blink_cnt[25];

    // ------------------------------------------------------------------------
    // UART Transceiver
    // ------------------------------------------------------------------------
    wire       rx_done;
    wire [7:0] rx_byte;

    uart_rx #(
        .CLKS_PER_BIT(CLKS_PER_BIT)
    ) u_uart_rx (
        .clk(clk),
        .rst_n(rst_n),
        .rx_serial(RsRx),
        .rx_done(rx_done),
        .rx_byte(rx_byte)
    );

    reg        tx_start;
    reg  [7:0] tx_byte;
    wire       tx_active;
    wire       tx_done;

    uart_tx #(
        .CLKS_PER_BIT(CLKS_PER_BIT)
    ) u_uart_tx (
        .clk(clk),
        .rst_n(rst_n),
        .tx_start(tx_start),
        .tx_byte(tx_byte),
        .tx_active(tx_active),
        .tx_serial(RsTx),
        .tx_done(tx_done)
    );

    // ------------------------------------------------------------------------
    // Novelty RMC PUF Core Instance
    // ------------------------------------------------------------------------
    reg                    puf_start;
    reg  [N-1:0]           puf_challenge;
    wire                   puf_done;
    wire                   puf_resp_bit;
    wire [STATE_WIDTH-1:0] puf_final_state;
    wire [N-1:0]           puf_rir_last;

    // Software UART dynamic round control registers
    reg [1:0]  uart_round_cfg;
    reg        use_uart_rounds;

    // 2-Stage DFF Synchronizer for asynchronous external slide switches
    reg [1:0] sw_sync_0, sw_sync_1;
    reg       sw_upper_any_0, sw_upper_any_1;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            sw_sync_0      <= 2'b10; // Default K=4 rounds
            sw_sync_1      <= 2'b10;
            sw_upper_any_0 <= 1'b0;
            sw_upper_any_1 <= 1'b0;
        end else begin
            sw_sync_0      <= sw[1:0];
            sw_sync_1      <= sw_sync_0;
            sw_upper_any_0 <= |sw[15:2];
            sw_upper_any_1 <= sw_upper_any_0;
        end
    end

    wire [1:0] round_cfg_active = use_uart_rounds ? uart_round_cfg : sw_sync_1;
    reg  [1:0] round_cfg_latched;

    rmc_puf_top #(
        .N(N),
        .MX(MX),
        .MY(MY),
        .WX(WX),
        .WY(WY),
        .STATE_WIDTH(STATE_WIDTH),
        .START_MODE(1), // START_MODE 1: Challenge-derived start state
        .DEFAULT_ROUNDS(4),
        .STEPS_PER_ROUND(32)
    ) u_rmc_puf (
        .clk(clk),
        .rst_n(rst_n),
        .start(puf_start),
        .challenge_in(puf_challenge),
        .round_cfg(round_cfg_latched),
        .done(puf_done),
        .resp_bit(puf_resp_bit),
        .final_state(puf_final_state),
        .rir_last(puf_rir_last),
        .debug_state_x(),
        .debug_state_y(),
        .debug_current_round(),
        .debug_step_count()
    );

    // ------------------------------------------------------------------------
    // Command Parser & Protocol Engine
    // ------------------------------------------------------------------------
    localparam P_IDLE         = 4'd0;
    localparam P_GET_CMD      = 4'd1;
    localparam P_GET_CHAL     = 4'd2;
    localparam P_GET_STREAM_H = 4'd3;
    localparam P_GET_STREAM_L = 4'd4;
    localparam P_EXEC_PUF     = 4'd5;
    localparam P_TX_HEADER    = 4'd6;
    localparam P_TX_PAYLOAD   = 4'd7;
    localparam P_TX_STREAM    = 4'd8;
    localparam P_GET_ROUNDS   = 4'd9;

    reg [3:0]  proto_state;
    reg [7:0]  current_cmd;
    reg [2:0]  chal_byte_idx;
    reg [63:0] rx_challenge_buf;
    reg [15:0] stream_count;
    reg [3:0]  tx_idx;

    reg [63:0] lfsr_challenge = 64'hA5A5_5A5A_1234_5678;

    reg                   latched_resp;
    reg [STATE_WIDTH-1:0] latched_state;

    // Stream mode pending response register to guarantee zero dropped packets
    reg                   stream_resp_pending;
    reg                   stream_resp_bit;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            proto_state         <= P_IDLE;
            current_cmd         <= 8'd0;
            chal_byte_idx       <= 3'd0;
            rx_challenge_buf    <= 64'd0;
            stream_count        <= 16'd0;
            tx_idx              <= 4'd0;
            tx_start            <= 1'b0;
            tx_byte             <= 8'd0;
            uart_round_cfg      <= 2'b10; // Default K=4 rounds
            use_uart_rounds     <= 1'b0;
            round_cfg_latched   <= 2'b10;
            puf_start           <= 1'b0;
            puf_challenge       <= 64'd0;
            latched_resp        <= 1'b0;
            latched_state       <= {STATE_WIDTH{1'b0}};
            lfsr_challenge      <= 64'hA5A5_5A5A_1234_5678;
            stream_resp_pending <= 1'b0;
            stream_resp_bit     <= 1'b0;
        end else begin
            tx_start  <= 1'b0;
            puf_start <= 1'b0;

            // Independently capture puf_done during stream mode
            if (proto_state == P_TX_STREAM && puf_done) begin
                stream_resp_pending <= 1'b1;
                stream_resp_bit     <= puf_resp_bit;
                latched_resp        <= puf_resp_bit;
                latched_state       <= puf_final_state;
            end

            case (proto_state)
                P_IDLE: begin
                    chal_byte_idx <= 3'd0;
                    tx_idx        <= 4'd0;
                    if (rx_done && rx_byte == 8'hAA) begin
                        proto_state <= P_GET_CMD;
                    end
                end

                P_GET_CMD: begin
                    if (rx_done) begin
                        current_cmd <= rx_byte;
                        if (rx_byte == 8'h01) begin
                            chal_byte_idx <= 3'd0;
                            proto_state   <= P_GET_CHAL;
                        end else if (rx_byte == 8'h02) begin
                            proto_state   <= P_TX_HEADER;
                        end else if (rx_byte == 8'h03) begin
                            proto_state   <= P_GET_STREAM_H;
                        end else if (rx_byte == 8'h04) begin
                            proto_state   <= P_GET_ROUNDS;
                        end else begin
                            proto_state   <= P_IDLE;
                        end
                    end
                end

                P_GET_CHAL: begin
                    if (rx_done) begin
                        rx_challenge_buf <= {rx_challenge_buf[55:0], rx_byte};
                        if (chal_byte_idx == 3'd7) begin
                            puf_challenge     <= {rx_challenge_buf[55:0], rx_byte};
                            round_cfg_latched <= round_cfg_active;
                            puf_start         <= 1'b1;
                            proto_state       <= P_EXEC_PUF;
                        end else begin
                            chal_byte_idx <= chal_byte_idx + 1'b1;
                        end
                    end
                end

                P_GET_STREAM_H: begin
                    if (rx_done) begin
                        stream_count[15:8] <= rx_byte;
                        proto_state        <= P_GET_STREAM_L;
                    end
                end

                P_GET_STREAM_L: begin
                    if (rx_done) begin
                        stream_count[7:0] <= rx_byte;
                        puf_challenge     <= lfsr_challenge;
                        round_cfg_latched <= round_cfg_active;
                        puf_start         <= 1'b1;
                        proto_state       <= P_TX_STREAM;
                    end
                end

                P_GET_ROUNDS: begin
                    if (rx_done) begin
                        // rx_byte is K value: 2 (2'b00), 3 (2'b01), or 4 (2'b10)
                        if (rx_byte == 8'd2)
                            uart_round_cfg <= 2'b00;
                        else if (rx_byte == 8'd3)
                            uart_round_cfg <= 2'b01;
                        else
                            uart_round_cfg <= 2'b10; // K=4
                        use_uart_rounds <= 1'b1;
                        proto_state     <= P_TX_HEADER; // Echo back acknowledgment
                    end
                end

                P_EXEC_PUF: begin
                    if (puf_done) begin
                        latched_resp  <= puf_resp_bit;
                        latched_state <= puf_final_state;
                        proto_state   <= P_TX_HEADER;
                    end
                end

                P_TX_HEADER: begin
                    if (!tx_active && !tx_start) begin
                        tx_byte  <= 8'h55; // Response header
                        tx_start <= 1'b1;
                        tx_idx   <= 4'd0;
                        proto_state <= P_TX_PAYLOAD;
                    end
                end

                P_TX_PAYLOAD: begin
                    if (!tx_active && !tx_start) begin
                        case (tx_idx)
                            4'd0: begin
                                tx_byte  <= current_cmd;
                                tx_start <= 1'b1;
                                tx_idx   <= tx_idx + 1'b1;
                            end
                            4'd1: begin
                                if (current_cmd == 8'h01) begin
                                    tx_byte  <= {7'd0, latched_resp};
                                    tx_start <= 1'b1;
                                    tx_idx   <= tx_idx + 1'b1;
                                end else if (current_cmd == 8'h02) begin
                                    tx_byte  <= 8'h4E; // 'N' (Novelty PUF identifier)
                                    tx_start <= 1'b1;
                                    tx_idx   <= tx_idx + 1'b1;
                                end else if (current_cmd == 8'h04) begin
                                    tx_byte  <= {6'b000000, uart_round_cfg}; // Echo configured round bits
                                    tx_start <= 1'b1;
                                    tx_idx   <= 4'd4; // Jump directly to terminator
                                end
                            end
                            4'd2: begin
                                if (current_cmd == 8'h01) begin
                                    tx_byte  <= latched_state[7:0]; // 12-bit Final state {Sy, Sx} low byte
                                    tx_start <= 1'b1;
                                    tx_idx   <= tx_idx + 1'b1;
                                end else if (current_cmd == 8'h02) begin
                                    tx_byte  <= 8'h50; // 'P' (Novelty PUF identifier)
                                    tx_start <= 1'b1;
                                    tx_idx   <= tx_idx + 1'b1;
                                end
                            end
                            4'd3: begin
                                if (current_cmd == 8'h01) begin
                                    tx_byte  <= {4'b0000, latched_state[11:8]}; // Final state high nibble
                                    tx_start <= 1'b1;
                                    tx_idx   <= tx_idx + 1'b1;
                                end else if (current_cmd == 8'h02) begin
                                    tx_byte  <= 8'h32; // '2' (2-D Torus)
                                    tx_start <= 1'b1;
                                    tx_idx   <= tx_idx + 1'b1;
                                end
                            end
                            4'd4: begin
                                tx_byte     <= 8'hAA; // Packet terminator
                                tx_start    <= 1'b1;
                                proto_state <= P_IDLE;
                            end
                            default: proto_state <= P_IDLE;
                        endcase
                    end
                end

                P_TX_STREAM: begin
                    if (stream_resp_pending && !tx_active && !tx_start) begin
                        tx_byte             <= {7'd0, stream_resp_bit};
                        tx_start            <= 1'b1;
                        stream_resp_pending <= 1'b0;

                        if (stream_count > 16'd1) begin
                            stream_count <= stream_count - 1'b1;
                            lfsr_challenge <= {lfsr_challenge[62:0],
                                              lfsr_challenge[63] ^ lfsr_challenge[62] ^
                                              lfsr_challenge[60] ^ lfsr_challenge[59]};
                            puf_challenge <= {lfsr_challenge[62:0],
                                              lfsr_challenge[63] ^ lfsr_challenge[62] ^
                                              lfsr_challenge[60] ^ lfsr_challenge[59]};
                            puf_start <= 1'b1;
                        end else begin
                            stream_count <= 16'd0;
                            proto_state  <= P_IDLE;
                        end
                    end
                end

                default: proto_state <= P_IDLE;
            endcase
        end
    end

    // ------------------------------------------------------------------------
    // Visual Status LEDs on Basys-3 Board
    // ------------------------------------------------------------------------
    assign led[0]     = latched_resp;               // Response bit R
    assign led[6:1]   = latched_state[5:0];         // 2-D State Sx [5:0] (0 to 63)
    assign led[12:7]  = latched_state[11:6];        // 2-D State Sy [5:0] (0 to 63)
    assign led[13]    = (proto_state == P_EXEC_PUF);// PUF active
    assign led[14]    = puf_done;                   // Strobe on completion
    assign led[15]    = heartbeat ^ sw_upper_any_1; // Heartbeat LED (0.5s blinker)

endmodule
