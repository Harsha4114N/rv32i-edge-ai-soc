# RV32I Edge-AI System-on-Chip (SkyWater 130nm RTL-to-GDSII)

An end-to-end **32-bit RISC-V (`RV32I`) Edge-AI SoC** integrating a 4-stage pipelined processor, Wishbone B4 interconnect, SPI sensor master, UART transmitter, and a custom **4-lane parallel INT8 MAC + ReLU neural network accelerator** with hardware interrupt support—synthesized, placed, routed, and verified on **SkyWater 130nm (`sky130A`)** via **OpenLane 2**.

![Full Die Layout](docs/01_full_die_gds_layout.jpeg)

---

## System Architecture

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
             +------------+   +----+---+  +--+----+  +-+-----+  +------------+
             v                v        v  v       v  v       v               v
      +-------------+  +-----------+  +------------+  +-------------+  +---------------+
      |  rv32_dmem  |  | uart_tx   |  | spi_master |  |   Timer /   |  | ai_mac_accel  |
      | (Data RAM)  |  |  (8N1)    |  |  (Mode 0)  |  | IRQ Ctrl   |  | 4x INT8 MAC   |
      +-------------+  +-----+-----+  +------+-----+  +-------------+  | + ReLU + IRQ  |
                             |               |                         +-------+-------+
                             v               v                                 |
                          uart_tx     sclk/mosi/miso/cs_n              ai_irq (mcause 0x10)
```

---

## Silicon PPA & Signoff Metrics (`sky130_fd_sc_hd`)

| Metric | Signoff Result | Notes |
| :--- | :---: | :--- |
| **Process Technology** | SkyWater 130nm (`sky130A`) | High-density standard cell library (`sky130_fd_sc_hd`) |
| **Die Area** | `485,794 µm²` (`0.486 mm²`) | `697 µm × 697 µm` total die footprint |
| **Core Area & Utilization** | `462,631 µm²` (`59.67%`) | `47,231` placed & routed standard cells |
| **Total Wirelength** | `831,879 µm` (`0.832 m`) | Multi-layer Manhattan routing (`li1` through `met5`) |
| **Timing Closure (All 9 PVT Corners)** | **`0.00 ns` Setup & Hold WNS** | Closed across `tt_025C_1v80`, `ss_100C_1v60`, and `ff_n40C_1v95` |
| **Magic DRC & Netgen LVS** | **Passed (0 Errors)** | Physical layout matches RTL/post-route netlist 1:1 |
| **Post-Route Gate-Level Sim** | **Passed (`815 cycles`)** | Verified on `final/nl/rv32_soc_top.nl.v` (`47,231` cells) |

---

## Hardware-Software Edge-AI Execution Flow

1. **Sensor Acquisition (`SPI Master @ 0x1000_0010`):** Firmware transmits command `0xA5` over Mode-0 SPI and captures live INT8 sensor sample `0x14` (`+20`).
2. **Parallel Inference (`ai_mac_accel @ 0x2000_0000`):** The RISC-V core packs 8-element INT8 activation and weight vectors into accelerator scratchpads and triggers `CTRL.GO`. The accelerator executes 4 parallel INT8 multiply-accumulates per cycle with bias addition, right-shift quantization, and ReLU activation.
3. **Interrupt-Driven Wakeup (`mtvec = 0x180`):** Upon completion, `ai_mac_accel` asserts `ai_irq`, trapping the core (`mcause = 0x8000_0010`) to read Class 0 (`16`) and Class 1 (`133`) inference scores.
4. **Telemetry Output (`UART TX @ 0x1000_0000`):** Argmax classification selects Class 1 (`133 > 16`) and serializes `"AI:1\n"` over 8N1 UART.

---

## Physical Design & Verification Gallery

| I/O Pin Ring & Core Routing | Standard-Cell Rows & Vias | Post-Route Gate-Level Signoff |
| :---: | :---: | :---: |
| ![I/O Pin Ring](docs/02_io_pin_ring_routing.jpeg) | ![Standard Cell Detail](docs/03_stdcell_via_detail.jpeg) | ![Post-Route Verification](docs/04_postroute_gls_signoff.jpeg) |
