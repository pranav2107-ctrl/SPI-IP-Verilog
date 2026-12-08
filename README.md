# SPI IP Core in Verilog

A synthesizable SPI master and slave in plain Verilog-2001. Both support all four modes (CPOL/CPHA), MSB-first transfers and a configurable word width. Includes a self-checking testbench.

**Author:** Bapanapalle Pranav

---

![SPI waveforms](docs/spi_modes.png)

*Modes 0 and 3 from simulation: the master sends 0xA5 while the slave sends 0x3C.*

## Modules

| Module | Parameters | Notes |
| --- | --- | --- |
| `spi_master` | `DATA_WIDTH` (8), `CLK_DIV` (8) | MSB first. SCLK = clk / (2 x `CLK_DIV`). `cpol` and `cpha` select the mode. Pulse `start` for one clock while `busy` is low; `cs_n` stays low for the whole frame and `done` pulses when `rx_data` is valid |
| `spi_slave` | `DATA_WIDTH` (8) | Synchronises `sclk`, `cs_n` and `mosi` to `clk`, so `clk` should be at least about 8x faster than SCLK. Sends `tx_data` while selected and delivers `rx_data` with a one-clock `rx_done` pulse |

| Mode | CPOL | CPHA | Idle SCLK | Data sampled on |
| --- | --- | --- | --- | --- |
| 0 | 0 | 0 | low | rising edge |
| 1 | 0 | 1 | low | falling edge |
| 2 | 1 | 0 | high | falling edge |
| 3 | 1 | 1 | high | rising edge |

Use `CLK_DIV >= 4` for the master (the MISO input is synchronised), and `CLK_DIV >= 8` when connecting it to `spi_slave`.

Example:

```verilog
spi_master #(.DATA_WIDTH(8), .CLK_DIV(8)) u_spi (
    .clk(clk), .rst(rst),
    .start(start), .tx_data(tx_data), .cpol(1'b0), .cpha(1'b0),
    .rx_data(rx_data), .busy(busy), .done(done),
    .sclk(sclk), .mosi(mosi), .miso(miso), .cs_n(cs_n)
);
```

## Repository structure

```
SPI-IP-Verilog/
├── README.md
├── LICENSE
├── .gitignore
├── rtl/   spi_master.v  spi_slave.v
├── tb/    tb_spi.v
├── sim/   run_all.sh  run_all.bat
└── docs/  spi_modes.png
```

## How to simulate

Install [Icarus Verilog](https://bleyer.org/icarus/) (Windows) or `sudo apt install iverilog gtkwave` (Linux), then:

```bash
./sim/run_all.sh        # Linux / macOS / Git Bash
sim\run_all.bat         # Windows
```

Or by hand:

```bash
iverilog -g2005 -s tb_spi -o tb_spi.vvp rtl/spi_master.v rtl/spi_slave.v tb/tb_spi.v
vvp tb_spi.vvp
```

The testbench prints one `PASS` or `FAIL` line and dumps `tb_spi.vcd` for GTKWave. In Vivado or Questa, add `rtl/*` as design sources and `tb/tb_spi.v` as the simulation top.

`tb_spi` checks:

- all four modes with four 8-bit transfers each, full duplex (both sides must receive the other side's word)
- 16-bit words in every mode (the parameterised width)
- idle SCLK level equals CPOL, `cs_n` returns high, and its low time is the expected frame length
- the slave against an independent behavioural master whose MOSI changes late, so a wrong sampling edge is detected

## Limitations

- One frame per `start`: `cs_n` toggles every frame
- Single slave select, no multi-slave decoding
- The testbench checks functionality, not timing on a specific FPGA

## License

Released under the [MIT License](LICENSE).
