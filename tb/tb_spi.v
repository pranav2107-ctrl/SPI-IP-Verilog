`timescale 1ns / 1ps
// Master <-> slave test of all four SPI modes with 8-bit words, plus 16-bit words.
// Every transfer is full duplex: both sides must receive the other side's word.
module tb_spi;

    localparam CLK_DIV = 8;

    reg         clk, rst, start, cpol, cpha;
    reg  [7:0]  m_tx, s_tx;
    wire [7:0]  m_rx, s_rx;
    wire        busy, done, sclk, mosi, miso, cs_n, s_done;

    reg         start16;
    reg  [15:0] m_tx16, s_tx16;
    wire [15:0] m_rx16, s_rx16;
    wire        busy16, done16, sclk16, mosi16, miso16, cs_n16, s_done16;

    // independent behavioural master (MOSI changes 4 clocks after the shifting edge) for a second slave
    localparam HP = 16;
    reg         sclk_b, cs_b, mosi_b;
    reg  [7:0]  sb_tx, bm_rx;
    wire        miso_b, sb_done;
    wire [7:0]  sb_rx;

    integer errors, mode, k, cs_low_clocks;
    reg [7:0] mlist [0:3];
    reg [7:0] slist [0:3];

    spi_master #(.DATA_WIDTH(8), .CLK_DIV(CLK_DIV)) m
    (
        .clk(clk), .rst(rst), .start(start), .tx_data(m_tx), .cpol(cpol), .cpha(cpha),
        .rx_data(m_rx), .busy(busy), .done(done), .sclk(sclk), .mosi(mosi), .miso(miso), .cs_n(cs_n)
    );

    spi_slave #(.DATA_WIDTH(8)) s
    (
        .clk(clk), .rst(rst), .sclk(sclk), .cs_n(cs_n), .mosi(mosi), .cpol(cpol), .cpha(cpha),
        .tx_data(s_tx), .miso(miso), .rx_data(s_rx), .rx_done(s_done)
    );

    spi_master #(.DATA_WIDTH(16), .CLK_DIV(CLK_DIV)) m16
    (
        .clk(clk), .rst(rst), .start(start16), .tx_data(m_tx16), .cpol(cpol), .cpha(cpha),
        .rx_data(m_rx16), .busy(busy16), .done(done16), .sclk(sclk16), .mosi(mosi16), .miso(miso16), .cs_n(cs_n16)
    );

    spi_slave #(.DATA_WIDTH(16)) s16
    (
        .clk(clk), .rst(rst), .sclk(sclk16), .cs_n(cs_n16), .mosi(mosi16), .cpol(cpol), .cpha(cpha),
        .tx_data(s_tx16), .miso(miso16), .rx_data(s_rx16), .rx_done(s_done16)
    );

    spi_slave #(.DATA_WIDTH(8)) sb
    (
        .clk(clk), .rst(rst), .sclk(sclk_b), .cs_n(cs_b), .mosi(mosi_b), .cpol(cpol), .cpha(cpha),
        .tx_data(sb_tx), .miso(miso_b), .rx_data(sb_rx), .rx_done(sb_done)
    );

    always #5 clk = ~clk;

    // frame length: cs_n must stay low for 2*DATA_WIDTH half periods plus setup and finish
    always @(posedge clk) if (!cs_n) cs_low_clocks = cs_low_clocks + 1;

    task xfer8;
        input [7:0] mtx;
        input [7:0] stx;
        begin
            cs_low_clocks = 0;
            #1 m_tx = mtx; s_tx = stx; start = 1;
            @(posedge clk);
            #1 start = 0;
            @(posedge done);
            repeat (3) @(posedge clk);
            if (m_rx !== stx) begin
                errors = errors + 1;
                $display("FAIL mode %0d: master received %h, slave sent %h", {cpol, cpha}, m_rx, stx);
            end
            if (s_rx !== mtx) begin
                errors = errors + 1;
                $display("FAIL mode %0d: slave received %h, master sent %h", {cpol, cpha}, s_rx, mtx);
            end
            if (sclk !== cpol || cs_n !== 1'b1 || busy !== 1'b0) begin
                errors = errors + 1;
                $display("FAIL mode %0d: idle state wrong (sclk=%b cs_n=%b busy=%b)", {cpol, cpha}, sclk, cs_n, busy);
            end
            if (cs_low_clocks != (2 * 8 + 2) * CLK_DIV + 1 && cs_low_clocks != (2 * 8 + 2) * CLK_DIV) begin
                errors = errors + 1;
                $display("FAIL mode %0d: cs_n low for %0d clocks (expected about %0d)", {cpol, cpha}, cs_low_clocks, (2 * 8 + 2) * CLK_DIV);
            end
        end
    endtask

    // behavioural SPI master with a slow clock and late-changing MOSI
    task bm_xfer;
        input [7:0] txw;
        input [7:0] stx;
        integer b;
        begin
            sb_tx = stx;
            repeat (6) @(posedge clk);
            #1 cs_b = 0;
            if (cpha == 1'b0) mosi_b = txw[7];
            repeat (HP) @(posedge clk);
            for (b = 0; b < 8; b = b + 1) begin
                #1 sclk_b = ~cpol;                                  // leading edge
                if (cpha == 1'b0) begin
                    bm_rx[7 - b] = miso_b;                          // sample on the leading edge
                    repeat (HP) @(posedge clk);
                end
                else begin
                    repeat (4) @(posedge clk);
                    #1 mosi_b = txw[7 - b];                         // data changes late
                    repeat (HP - 4) @(posedge clk);
                end
                #1 sclk_b = cpol;                                   // trailing edge
                if (cpha == 1'b1) begin
                    bm_rx[7 - b] = miso_b;                          // sample on the trailing edge
                    repeat (HP) @(posedge clk);
                end
                else begin
                    repeat (4) @(posedge clk);
                    if (b < 7) #1 mosi_b = txw[6 - b];              // data changes late
                    repeat (HP - 4) @(posedge clk);
                end
            end
            #1 cs_b = 1;
            repeat (6) @(posedge clk);
            if (sb_rx !== txw || bm_rx !== stx) begin
                errors = errors + 1;
                $display("FAIL behavioural master mode %0d: slave got %h (sent %h), master got %h (slave sent %h)",
                         {cpol, cpha}, sb_rx, txw, bm_rx, stx);
            end
        end
    endtask

    task xfer16;
        input [15:0] mtx;
        input [15:0] stx;
        begin
            #1 m_tx16 = mtx; s_tx16 = stx; start16 = 1;
            @(posedge clk);
            #1 start16 = 0;
            @(posedge done16);
            repeat (3) @(posedge clk);
            if (m_rx16 !== stx || s_rx16 !== mtx) begin
                errors = errors + 1;
                $display("FAIL 16-bit mode %0d: master got %h (sent by slave %h), slave got %h (sent by master %h)",
                         {cpol, cpha}, m_rx16, stx, s_rx16, mtx);
            end
        end
    endtask

    initial begin
        $dumpfile("tb_spi.vcd");
        $dumpvars(0, tb_spi);
    end

    initial begin
        errors = 0; cs_low_clocks = 0;
        sclk_b = 0; cs_b = 1; mosi_b = 0; sb_tx = 0; bm_rx = 0;
        mlist[0] = 8'hA5; mlist[1] = 8'hFF; mlist[2] = 8'h01; mlist[3] = 8'h5A;
        slist[0] = 8'h3C; slist[1] = 8'h00; slist[2] = 8'h80; slist[3] = 8'hC3;
        clk = 0; rst = 1; start = 0; start16 = 0; cpol = 0; cpha = 0;
        m_tx = 0; s_tx = 0; m_tx16 = 0; s_tx16 = 0;
        repeat (4) @(posedge clk);
        #1 rst = 0;
        repeat (6) @(posedge clk);

        for (mode = 0; mode < 4; mode = mode + 1) begin
            #1 cpol = mode[1]; cpha = mode[0];
            repeat (6) @(posedge clk);
            for (k = 0; k < 4; k = k + 1)
                xfer8(mlist[k], slist[k]);
            xfer16(16'hBEEF, 16'h1234);
            xfer16(16'h8001, 16'h7FFE);
            #1 sclk_b = cpol;
            bm_xfer(8'hA5, 8'h3C);
            bm_xfer(8'h96, 8'hE1);
        end

        if (errors == 0) $display("tb_spi: PASS (4 modes: master<->slave 8/16-bit, plus slave vs. independent behavioural master)");
        else             $display("tb_spi: FAIL (%0d errors)", errors);
        $finish;
    end

endmodule
