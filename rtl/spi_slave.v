`timescale 1ns / 1ps
// -----------------------------------------------------------------------------
// spi_slave: SPI slave, MSB first, all four modes (set cpol/cpha like the master)
//   sclk, cs_n and mosi are synchronised to clk, so clk should be at least
//   about 8 times faster than SCLK. The byte in tx_data is sent while cs_n is
//   low; the received word appears in rx_data with a one-clock rx_done pulse.
// -----------------------------------------------------------------------------
module spi_slave
#(
    parameter DATA_WIDTH = 8
)
(
    input                       clk,
    input                       rst,
    input                       sclk,
    input                       cs_n,
    input                       mosi,
    input                       cpol,
    input                       cpha,
    input      [DATA_WIDTH-1:0] tx_data,
    output                      miso,
    output reg [DATA_WIDTH-1:0] rx_data,
    output reg                  rx_done
);

    reg sclk_s1, sclk_s2, sclk_prev;
    reg cs_s1, cs_s2;
    reg mosi_s1, mosi_s2;

    reg [DATA_WIDTH-1:0] rx_shift;
    reg [DATA_WIDTH-1:0] tx_shift;
    reg [6:0]            bit_cnt;
    reg                  miso_r;

    wire sclk_rise   = sclk_s2 & ~sclk_prev;
    wire sclk_fall   = ~sclk_s2 & sclk_prev;
    wire lead_edge   = cpol ? sclk_fall : sclk_rise;     // first edge of an SCLK cycle
    wire trail_edge  = cpol ? sclk_rise : sclk_fall;
    wire sample_edge = cpha ? trail_edge : lead_edge;
    wire shift_edge  = cpha ? lead_edge  : trail_edge;

    assign miso = miso_r;

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            sclk_s1   <= 0;
            sclk_s2   <= 0;
            sclk_prev <= 0;
            cs_s1     <= 1;
            cs_s2     <= 1;
            mosi_s1   <= 0;
            mosi_s2   <= 0;
            rx_shift  <= 0;
            tx_shift  <= 0;
            bit_cnt   <= 0;
            miso_r    <= 0;
            rx_data   <= 0;
            rx_done   <= 0;
        end
        else begin
            sclk_s1   <= sclk;
            sclk_s2   <= sclk_s1;
            sclk_prev <= sclk_s2;
            cs_s1     <= cs_n;
            cs_s2     <= cs_s1;
            mosi_s1   <= mosi;
            mosi_s2   <= mosi_s1;
            rx_done   <= 0;

            if (cs_s2) begin
                // not selected: get ready for the next frame
                bit_cnt <= 0;
                miso_r  <= tx_data[DATA_WIDTH-1];
                if (cpha == 1'b0)
                    tx_shift <= {tx_data[DATA_WIDTH-2:0], 1'b0};
                else
                    tx_shift <= tx_data;
            end
            else begin
                if (sample_edge) begin
                    rx_shift <= {rx_shift[DATA_WIDTH-2:0], mosi_s2};
                    bit_cnt  <= bit_cnt + 1;
                    if (bit_cnt == DATA_WIDTH - 1) begin
                        rx_data <= {rx_shift[DATA_WIDTH-2:0], mosi_s2};
                        rx_done <= 1;
                    end
                end
                if (shift_edge) begin
                    miso_r   <= tx_shift[DATA_WIDTH-1];
                    tx_shift <= {tx_shift[DATA_WIDTH-2:0], 1'b0};
                end
            end
        end
    end

endmodule
