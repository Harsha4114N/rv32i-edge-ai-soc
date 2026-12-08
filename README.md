# RV32I Edge-AI SoC — Formally Verified RTL-to-GDSII (`sky130A`)

A 5-stage pipelined **RISC-V (`RV32I`) Edge-AI System-on-Chip** implemented in Verilog, formally verified end-to-end with **`riscv-formal` + `cvc5` (42/42 checks passing)**, and hardened to a DRC/LVS/Antenna-clean GDSII layout on **SkyWater 130 nm (`sky130A`)** using **OpenLane 2 (`v2.3.10`)**.

---

## Architecture Overview

* **CPU Core (`rv32_core_wb.v`):** 5-stage in-order pipeline (`IF` $\rightarrow$ `ID` $\rightarrow$ `EX` $\rightarrow$ `MEM` $\rightarrow$ `WB`) with `EX`/`MEM`/`WB` data forwarding, load-use hazard interlocking, multi-cycle Wishbone stall operand preservation, and a Machine-mode CSR & trap controller (`mstatus`, `mie`, `mtvec`, `mepc`, `mcause`, `mip`, `MRET`, external/timer/AI interrupts).
* **On-Chip Interconnect (`wb_interconnect.v`):** Wishbone B4 peripheral bus connecting instruction/data memories and memory-mapped accelerators.
* **Edge-AI Hardware Accelerator (`ai_mac_accel.v`):** Memory-mapped INT8 Multiply-Accumulate (MAC) + ReLU inference engine with hardware completion IRQ.
* **Peripherals:** Hardware SPI Master (`rv32_spi_master.v`), UART Transmitter (`rv32_uart_tx.v`), Instruction ROM (`rv32_imem.v`), and Data RAM (`rv32_dmem.v`).

---

## Multi-Layer Verification Scorecard

| Verification Layer | Toolchain / Artifact | Result | Coverage & Findings |
| :--- | :--- | :--- | :--- |
| **Formal Bounded Model Checking** | `riscv-formal` + SymbiYosys + `cvc5` | **42 / 42 PASS** | Proved all 37 `RV32I` instructions (`insn_*`), program counter monotonicity (`pc_fwd`, `pc_bwd`), retirement uniqueness (`unique`), causality (`causal`), and architectural register consistency (`reg_ch0` via `(* anyconst *)` symbolic tracking). |
| **Cycle-Accurate RTL Simulation** | Icarus Verilog (`tb_rv32_ai_soc.v`) | **PASS (831 cyc)** | Verified SPI sensor capture (`0xA5` $\rightarrow$ `0x14`), dual INT8 MAC+ReLU interrupts (`16` vs `133`), and UART telemetry (`AI:1`). |
| **Post-Route Gate-Level Sim** | `final/nl/rv32_soc_top.nl.v` + `sky130_fd_sc_hd` | **PASS (831 cyc)** | Zero X-propagation and cycle-exact functional equivalence against post-PnR standard-cell netlist. |

### Pipeline Hazard Caught & Proven via Formal BMC
During `reg_ch0` register-consistency verification, `cvc5` uncovered a subtle multi-cycle bus stall hazard: when an instruction in `EX` stalled on a Wishbone transaction (`wb_wait_stall`) on the exact cycle an older instruction retired from `WB`, the single-cycle `wb_rwe` pulse deasserted before `EX` resumed—leaving `ex_r1d`/`ex_r2d` with pre-writeback operands. Latching forwarded `wb_d` directly into `ex_r1d`/`ex_r2d` during `wb_wait_stall` resolved the hazard across all 42 formal proofs.

---

## Physical Design & Signoff (`sky130A` — `RUN_2026-12-08_03-45-36`)

| Metric | Signoff Value | Status |
| :--- | :--- | :--- |
| **PDK / Standard Cell Library** | `sky130A` / `sky130_fd_sc_hd` | — |
| **Standard Cell Count** | `61,701` cells | — |
| **Die Area** | `582,011 µm²` (`0.582 mm²`) | — |
| **Total Routed Wirelength** | `955,740 µm` | — |
| **Magic & KLayout DRC** | `0` violations | **PASS** |
| **Netgen LVS** | `0` mismatches | **PASS** |
| **Antenna Rule Check** | `0` net / `0` pin violations | **PASS** |
| **Typical Setup WNS (`tt_025C_1v80` @ `24.0 ns`)** | **`+8.748 ns`** ($F_{\max} = \mathbf{65.57\text{ MHz}}$) | **PASS** |
| **Fast Hold WNS (`ff_n40C_1v95`)** | **`+0.100 ns`** | **PASS** |
| **Slow-Slow Core $F_{\max}$ (`ss_100C_1v60`)** | **`40.47 MHz`** (`24.71 ns` min internal period) | Characterized |

## Visual Verification & Physical Layout Gallery

| `sky130A` Routed GDSII Layout (`0.582 mm²`, `61,701` cells) | `riscv-formal` + `cvc5` Verification Matrix (`42 / 42 PASS`) |
| :---: | :---: |
| ![Full-Chip GDSII Layout](docs/rv32_soc_top_gds.png) | ![Formal Verification Matrix](docs/05_formal_verification_matrix.jpeg.jpeg) |

| I/O Pin Ring & Power Grid Routing | Standard-Cell & Via Detail (`sky130_fd_sc_hd`) |
| :---: | :---: |
| ![I/O Pin Ring Routing](docs/02_io_pin_ring_routing.jpeg) | ![Standard-Cell Via Detail](docs/03_stdcell_via_detail.jpeg) |
