# RV32I Edge-AI System-on-Chip (SkyWater 130nm RTL-to-GDSII)

An end-to-end **32-bit RISC-V (`RV32I`) Edge-AI SoC** integrating a 4-stage pipelined processor, Wishbone B4 interconnect, SPI sensor master, UART transmitter, and a custom **2-stage pipelined 8-lane parallel INT8 NPU (`ai_mac_accel` v2.0)** with hardware interrupt support—synthesized, placed, routed, and verified on **SkyWater 130nm (`sky130A`)** via **OpenLane 2**.

![Full Die Layout](docs/01_full_die_gds_layout.jpeg)

---

## System Architecture (`v2.0` 2-Stage Pipelined 8-Lane NPU)

```text
                       +-------------------------------------------+
                       |         rv32_core_wb (RV32I Core)         |
                       |  4-Stage Pipeline + Forwarding + M-CSRs   |
                       +---------------------+---------------------+
                                             | Wishbone B4 Master
                       +---------------------v---------------------+
                       |           wb_interconnect (1x5)           |
                       +--+--------+---------+---------+--------+--+
                          |        |         |         |        |
             +------------+   +----+---+  +--+----+  +-+-----+  +---------------+
             v                v        v  v       v  v       v                  v
      +-------------+  +-----------+  +------------+  +-------------+  +-----------------+
      |  rv32_dmem  |  | uart_tx   |  | spi_master |  |   Timer /   |  |  ai_mac_accel   |
      | (Data RAM)  |  |  (8N1)    |  |  (Mode 0)  |  | IRQ Ctrl   |  | Even/Odd Banks  |
      +-------------+  +-----+-----+  +------+-----+  +-------------+  | Stage 1: 8xMUL  |
                             |               |                         | Stage 2: Tree + |
                             v               v                         |  Bias/Shift/ReLU|
                          uart_tx     sclk/mosi/miso/cs_n              +--------+--------+
                                                                                |
                                                                       ai_irq (mcause 0x10)
```

---

## Architectural Evolution & Silicon PPA Benchmark (`v1.0` vs. `v2.0`)

| Metric | `v1.0.0` (4-Lane Combinational) | `v2.0.0` (2-Stage Pipelined 8-Lane) | Delta / Scaling |
| :--- | :---: | :---: | :---: |
| **Process Technology** | SkyWater 130nm (`sky130A`) | SkyWater 130nm (`sky130A`) | `sky130_fd_sc_hd` |
| **Parallel Compute Lanes** | `4` INT8 MACs / cycle | **`8` INT8 MACs / cycle** | **`2.0×` vector width** |
| **NPU Pipeline Stages** | 1-stage combinational | **2-stage registered (`prod_reg[0..7]`)** | Multiplier/adder isolation |
| **Die Area** | `485,794 µm²` (`0.486 mm²`) | **`555,838 µm²` (`0.556 mm²`)** | `+14.4%` (`746 µm × 746 µm`) |
| **Core Area & Utilization** | `462,631 µm²` (`59.67%`) | **`531,485 µm²` (`58.43%`)** | `54,968` standard cells |
| **Total Routed Wirelength** | `831,879 µm` (`0.832 m`) | **`932,824 µm` (`0.933 m`)** | `li1` through `met5` |
| **Typical Timing (`tt_025C_1v80`)** | `30.0 ns` (`33.33 MHz`, `0.00 ns` WNS) | **`28.0 ns` (`35.71 MHz`, `0.00 ns` WNS)** | `+7.1%` typical $F_{\max}$ |
| **Peak NPU Throughput** | `133.3 MMAC/s` | **`285.7 MMAC/s`** | **`2.14×` compute throughput** |
| **Compute Density** | `274.4 MMAC/s/mm²` | **`514.0 MMAC/s/mm²`** | **`1.87×` area efficiency** |
| **Signoff (DRC / LVS / Antenna)** | DRC ✅ \| LVS ✅ \| 1 Antenna | **DRC ✅ \| LVS ✅ \| Antenna ✅ (`0` nets)** | **100% clean signoff** |
| **Post-Route Gate-Level Sim** | Passed (`815 cycles`) | **Passed (`815 cycles`)** | Verified on `54,968`-cell netlist |

---

## Hardware-Software Edge-AI Execution Flow

1. **Sensor Acquisition (`SPI Master @ 0x1000_0010`):** Firmware transmits command `0xA5` over Mode-0 SPI and captures live INT8 sensor sample `0x14` (`+20`).
2. **Pipelined 8-Lane Inference (`ai_mac_accel @ 0x2000_0000`):** The RISC-V core packs 8-element INT8 activation and weight vectors into dual even/odd scratchpad banks and triggers `CTRL.GO`. Stage 1 executes 8 parallel signed `8×8` multiplications per cycle; Stage 2 sums products via a balanced binary adder tree, applies bias + right-shift quantization + ReLU, and asserts `ai_irq`.
3. **Interrupt-Driven Wakeup (`mtvec = 0x180`):** Upon completion, `ai_mac_accel` traps the core (`mcause = 0x8000_0010`) to read Class 0 (`16`) and Class 1 (`133`) inference scores.
4. **Telemetry Output (`UART TX @ 0x1000_0000`):** Argmax classification selects Class 1 (`133 > 16`) and serializes `"AI:1\n"` over 8N1 UART.

---

## Physical Design & Verification Gallery

| I/O Pin Ring & Core Routing | Standard-Cell Rows & Vias | Post-Route Gate-Level Signoff |
| :---: | :---: | :---: |
| ![I/O Pin Ring](docs/02_io_pin_ring_routing.jpeg) | ![Standard Cell Detail](docs/03_stdcell_via_detail.jpeg) | ![Post-Route Verification](docs/04_postroute_gls_signoff.jpeg) |
