`timescale 1ns / 1ps
// -----------------------------------------------------------------------------
// spi_master: single-frame SPI master, MSB first, all four modes
//   cpol : idle level of SCLK
//   cpha : 0 = sample on the leading edge, 1 = sample on the trailing edge
//   SCLK frequency = clk / (2 * CLK_DIV)
//   Pulse 'start' for one clock while 'busy' is low. cs_n goes low for the
//   whole frame; 'done' pulses for one clock when rx_data is valid.
//   Keep CLK_DIV >= 4 so that the MISO synchroniser has time to settle.
// -----------------------------------------------------------------------------
module spi_master
#(
    parameter DATA_WIDTH = 8,
    parameter CLK_DIV    = 8
)
(
    input                       clk,
    input                       rst,
    input                       start,
    input      [DATA_WIDTH-1:0] tx_data,
    input                       cpol,
    input                       cpha,
    output reg [DATA_WIDTH-1:0] rx_data,
    output reg                  busy,
    output reg                  done,
    output reg                  sclk,
    output reg                  mosi,
    input                       miso,
    output reg                  cs_n
);

    localparam IDLE  = 2'd0;
    localparam SETUP = 2'd1;   // cs_n low, half a SCLK period before the first edge
    localparam XFER  = 2'd2;
    localparam FIN   = 2'd3;   // half a SCLK period after the last edge

    reg [1:0]            state;
    reg [15:0]           div_cnt;
    reg [6:0]            edge_cnt;     // counts the 2*DATA_WIDTH SCLK edges
    reg [DATA_WIDTH-1:0] tx_shift;
    reg [DATA_WIDTH-1:0] rx_shift;
    reg                  miso_s1;
    reg                  miso_s2;

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            state    <= IDLE;
            div_cnt  <= 0;
            edge_cnt <= 0;
            tx_shift <= 0;
            rx_shift <= 0;
            rx_data  <= 0;
            busy     <= 0;
            done     <= 0;
            sclk     <= 0;
            mosi     <= 0;
            cs_n     <= 1;
            miso_s1  <= 0;
            miso_s2  <= 0;
        end
        else begin
            done    <= 0;
            miso_s1 <= miso;
            miso_s2 <= miso_s1;

            case (state)
                IDLE: begin
                    sclk <= cpol;
                    if (start) begin
                        cs_n     <= 0;
                        busy     <= 1;
                        div_cnt  <= 0;
                        edge_cnt <= 0;
                        rx_shift <= 0;
                        if (cpha == 1'b0) begin               // first bit must be ready before the first edge
                            mosi     <= tx_data[DATA_WIDTH-1];
                            tx_shift <= {tx_data[DATA_WIDTH-2:0], 1'b0};
                        end
                        else begin
                            tx_shift <= tx_data;
                        end
                        state <= SETUP;
                    end
                end

                SETUP: begin
                    if (div_cnt == CLK_DIV - 1) begin
                        div_cnt <= 0;
                        state   <= XFER;
                    end
                    else begin
                        div_cnt <= div_cnt + 1;
                    end
                end

                XFER: begin
                    if (div_cnt == CLK_DIV - 1) begin
                        div_cnt <= 0;
                        sclk    <= ~sclk;
                        if (edge_cnt[0] == 1'b0) begin                      // leading edge
                            if (cpha == 1'b0)
                                rx_shift <= {rx_shift[DATA_WIDTH-2:0], miso_s2};
                            else begin
                                mosi     <= tx_shift[DATA_WIDTH-1];
                                tx_shift <= {tx_shift[DATA_WIDTH-2:0], 1'b0};
                            end
                        end
                        else begin                                          // trailing edge
                            if (cpha == 1'b1)
                                rx_shift <= {rx_shift[DATA_WIDTH-2:0], miso_s2};
                            else if (edge_cnt != 2 * DATA_WIDTH - 1) begin
                                mosi     <= tx_shift[DATA_WIDTH-1];
                                tx_shift <= {tx_shift[DATA_WIDTH-2:0], 1'b0};
                            end
                        end
                        if (edge_cnt == 2 * DATA_WIDTH - 1) begin
                            edge_cnt <= 0;
                            state    <= FIN;
                        end
                        else begin
                            edge_cnt <= edge_cnt + 1;
                        end
                    end
                    else begin
                        div_cnt <= div_cnt + 1;
                    end
                end

                FIN: begin
                    if (div_cnt == CLK_DIV - 1) begin
                        div_cnt <= 0;
                        cs_n    <= 1;
                        busy    <= 0;
                        done    <= 1;
                        rx_data <= rx_shift;
                        state   <= IDLE;
                    end
                    else begin
                        div_cnt <= div_cnt + 1;
                    end
                end
            endcase
        end
    end

endmodule
