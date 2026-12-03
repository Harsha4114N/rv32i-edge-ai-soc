#!/usr/bin/env python3
"""Two-pass RV32I assembler generating rv32_imem.v for Edge-AI inference."""

def u32(v):
    return v & 0xFFFFFFFF

def enc_r(funct7, rs2, rs1, funct3, rd, opcode=0x33):
    return u32((funct7 << 25) | (rs2 << 20) | (rs1 << 15) | (funct3 << 12) | (rd << 7) | opcode)

def enc_i(imm, rs1, funct3, rd, opcode=0x13):
    return u32(((imm & 0xFFF) << 20) | (rs1 << 15) | (funct3 << 12) | (rd << 7) | opcode)

def enc_s(imm, rs2, rs1, funct3, opcode=0x23):
    imm &= 0xFFF
    return u32(((imm >> 5) << 25) | (rs2 << 20) | (rs1 << 15) | (funct3 << 12) | ((imm & 0x1F) << 7) | opcode)

def enc_b(imm, rs2, rs1, funct3, opcode=0x63):
    imm &= 0x1FFF
    b12   = (imm >> 12) & 1
    b10_5 = (imm >> 5) & 0x3F
    b4_1  = (imm >> 1) & 0xF
    b11   = (imm >> 11) & 1
    return u32((b12 << 31) | (b10_5 << 25) | (rs2 << 20) | (rs1 << 15) | (funct3 << 12) | (b4_1 << 8) | (b11 << 7) | opcode)

def enc_u(imm20, rd, opcode=0x37):
    return u32(((imm20 & 0xFFFFF) << 12) | (rd << 7) | opcode)

def enc_j(imm, rd, opcode=0x6F):
    imm &= 0x1FFFFF
    b20    = (imm >> 20) & 1
    b10_1  = (imm >> 1) & 0x3FF
    b11    = (imm >> 11) & 1
    b19_12 = (imm >> 12) & 0xFF
    return u32((b20 << 31) | (b10_1 << 21) | (b11 << 20) | (b19_12 << 12) | (rd << 7) | opcode)

class Asm:
    def __init__(self):
        self.items = []
        self.labels = {}
        self.pc = 0

    def label(self, name):
        self.labels[name] = self.pc

    def org(self, addr):
        while self.pc < addr:
            self.nop()

    def add(self, fn, note=""):
        self.items.append((self.pc, fn, note))
        self.pc += 4

    def nop(self):
        self.add(lambda pc, l: enc_i(0, 0, 0, 0), "NOP")

a = Asm()
x0, ra, t0, t1, t2 = 0, 1, 5, 6, 7
s0, s1, a0, a5 = 8, 9, 10, 15
s2, s3, s4, s5, t3, t4 = 18, 19, 20, 21, 28, 29

# 1. Configure Machine-Mode Trap Vector (0x180) & Enable AI_IRQ (mie[16])
a.add(lambda pc, l: enc_i(0x180, x0, 0, t0),          "ADDI t0, x0, 0x180")
a.add(lambda pc, l: enc_i(0x305, t0, 1, x0, 0x73),    "CSRRW mtvec, t0")
a.add(lambda pc, l: enc_u(0x00010, t0),               "LUI  t0, 0x00010 (mie.AIE)")
a.add(lambda pc, l: enc_i(0x304, t0, 1, x0, 0x73),    "CSRRW mie, t0")
a.add(lambda pc, l: enc_i(8, x0, 0, t0),              "ADDI t0, x0, 8 (mstatus.MIE)")
a.add(lambda pc, l: enc_i(0x300, t0, 1, x0, 0x73),    "CSRRW mstatus, t0")

# 2. Read Live Sensor Byte via SPI Master (0x1800_0010)
a.add(lambda pc, l: enc_u(0x10000, t0),               "LUI  t0, 0x10000")
a.add(lambda pc, l: enc_i(0xA5, x0, 0, t1),           "ADDI t1, x0, 0xA5")
a.add(lambda pc, l: enc_s(0x10, t1, t0, 2),           "SW   t1, 0x10(t0) (SPI_TX)")
a.nop()
a.label("spi_wait")
a.add(lambda pc, l: enc_i(0x14, t0, 2, t2, 0x03),     "LW   t2, 0x14(t0) (SPI_STATUS)")
a.add(lambda pc, l: enc_b(l["spi_wait"] - pc, x0, t2, 1), "BNE t2, x0, spi_wait")
a.add(lambda pc, l: enc_i(0x18, t0, 2, s2, 0x03),     "LW   s2, 0x18(t0) (SPI_RX=20)")

# 3. Pack 8 INT8 Features into ACT_MEM[0..1] (0x2000_00C0..C4)
a.add(lambda pc, l: enc_u(0x0CFB1, t1),               "LUI  t1, 0x0CFB1")
a.add(lambda pc, l: enc_i(-0x600, t1, 0, t1),         "ADDI t1, t1, -0x600")
a.add(lambda pc, l: enc_r(0, s2, t1, 6, s3),          "OR   s3, t1, s2 (0x0CFB0A14)")
a.add(lambda pc, l: enc_u(0x06100, t2),               "LUI  t2, 0x06100")
a.add(lambda pc, l: enc_i(-0x3F8, t2, 0, t2),         "ADDI t2, t2, -0x3F8 (0x060FFC08)")
a.add(lambda pc, l: enc_u(0x20000, t0),               "LUI  t0, 0x20000 (AI_ACCEL)")
a.add(lambda pc, l: enc_s(0xC0, s3, t0, 2),           "SW   s3, 0xC0(t0) (ACT_MEM[0])")
a.add(lambda pc, l: enc_s(0xC4, t2, t0, 2),           "SW   t2, 0xC4(t0) (ACT_MEM[1])")

# 4. Run Class 0 Neuron (NORMAL): W0=[1,2,1,1,1,1,1,1], BIAS=-40, SHIFT=1 -> 16
a.add(lambda pc, l: enc_u(0x01010, t1),               "LUI  t1, 0x01010")
a.add(lambda pc, l: enc_i(0x201, t1, 0, t1),          "ADDI t1, t1, 0x201")
a.add(lambda pc, l: enc_u(0x01010, t2),               "LUI  t2, 0x01010")
a.add(lambda pc, l: enc_i(0x101, t2, 0, t2),          "ADDI t2, t2, 0x101")
a.add(lambda pc, l: enc_s(0x80, t1, t0, 2),           "SW   t1, 0x80(t0) (WGT_MEM[0])")
a.add(lambda pc, l: enc_s(0x84, t2, t0, 2),           "SW   t2, 0x84(t0) (WGT_MEM[1])")
a.add(lambda pc, l: enc_i(2, x0, 0, t1),              "ADDI t1, x0, 2 (VEC_LEN=2)")
a.add(lambda pc, l: enc_s(0x04, t1, t0, 2),           "SW   t1, 0x04(t0)")
a.add(lambda pc, l: enc_i(-40, x0, 0, t1),            "ADDI t1, x0, -40 (BIAS=-40)")
a.add(lambda pc, l: enc_s(0x08, t1, t0, 2),           "SW   t1, 0x08(t0)")
a.add(lambda pc, l: enc_i(1, x0, 0, t1),              "ADDI t1, x0, 1 (SHIFT=1)")
a.add(lambda pc, l: enc_s(0x0C, t1, t0, 2),           "SW   t1, 0x0C(t0)")
a.add(lambda pc, l: enc_i(0, x0, 0, s4),              "ADDI s4, x0, 0 (irq_flag=0)")
a.add(lambda pc, l: enc_i(3, x0, 0, t1),              "ADDI t1, x0, 3 (GO|IRQ_EN)")
a.add(lambda pc, l: enc_s(0x00, t1, t0, 2),           "SW   t1, 0x00(t0) (CTRL)")
a.label("wait_c0")
a.add(lambda pc, l: enc_b(l["wait_c0"] - pc, x0, s4, 0), "BEQ s4, x0, wait_c0")
a.add(lambda pc, l: enc_i(0x10, t0, 2, s0, 0x03),     "LW   s0, 0x10(t0) (OUT_VAL=16)")

# 5. Run Class 1 Neuron (ANOMALY): W1=[4,3,-2,3,2,-3,4,2], BIAS=10, SHIFT=1 -> 133
a.add(lambda pc, l: enc_u(0x03FE0, t1),               "LUI  t1, 0x03FE0")
a.add(lambda pc, l: enc_i(0x304, t1, 0, t1),          "ADDI t1, t1, 0x304")
a.add(lambda pc, l: enc_u(0x02050, t2),               "LUI  t2, 0x02050")
a.add(lambda pc, l: enc_i(-0x2FE, t2, 0, t2),         "ADDI t2, t2, -0x2FE")
a.add(lambda pc, l: enc_s(0x80, t1, t0, 2),           "SW   t1, 0x80(t0) (WGT_MEM[0])")
a.add(lambda pc, l: enc_s(0x84, t2, t0, 2),           "SW   t2, 0x84(t0) (WGT_MEM[1])")
a.add(lambda pc, l: enc_i(10, x0, 0, t1),             "ADDI t1, x0, 10 (BIAS=10)")
a.add(lambda pc, l: enc_s(0x08, t1, t0, 2),           "SW   t1, 0x08(t0)")
a.add(lambda pc, l: enc_i(0, x0, 0, s4),              "ADDI s4, x0, 0 (irq_flag=0)")
a.add(lambda pc, l: enc_i(3, x0, 0, t1),              "ADDI t1, x0, 3 (GO|IRQ_EN)")
a.add(lambda pc, l: enc_s(0x00, t1, t0, 2),           "SW   t1, 0x00(t0) (CTRL)")
a.label("wait_c1")
a.add(lambda pc, l: enc_b(l["wait_c1"] - pc, x0, s4, 0), "BEQ s4, x0, wait_c1")
a.add(lambda pc, l: enc_i(0x10, t0, 2, s1, 0x03),     "LW   s1, 0x10(t0) (OUT_VAL=133)")

# 6. Store Scores to Data RAM & Stream "AI:1\n" over UART
a.add(lambda pc, l: enc_s(0x00, s0, x0, 2),           "SW   s0, 0x00(x0) (DMEM[0]=16)")
a.add(lambda pc, l: enc_s(0x04, s1, x0, 2),           "SW   s1, 0x04(x0) (DMEM[1]=133)")
a.add(lambda pc, l: enc_u(0x10000, t0),               "LUI  t0, 0x10000 (UART)")
for ch in [ord('A'), ord('I'), ord(':')]:
    a.add(lambda pc, l, c=ch: enc_i(c, x0, 0, a0),    f"ADDI a0, x0, {ch}")
    a.add(lambda pc, l: enc_j(l["uart_putc"] - pc, ra), "JAL ra, uart_putc")
a.add(lambda pc, l: enc_b(l["class0"] - pc, s0, s1, 4), "BLT s1, s0, class0")
a.add(lambda pc, l: enc_i(ord('1'), x0, 0, a0),       "ADDI a0, x0, '1'")
a.add(lambda pc, l: enc_j(l["send_nl"] - pc, ra),   "JAL  ra, send_nl")
a.label("class0")
a.add(lambda pc, l: enc_i(ord('0'), x0, 0, a0),       "ADDI a0, x0, '0'")
a.label("send_nl")
a.add(lambda pc, l: enc_j(l["uart_putc"] - pc, ra), "JAL  ra, uart_putc")
a.add(lambda pc, l: enc_i(10, x0, 0, a0),             "ADDI a0, x0, '\\n'")
a.add(lambda pc, l: enc_j(l["uart_putc"] - pc, ra), "JAL  ra, uart_putc")
a.add(lambda pc, l: enc_i(0x04, x0, 2, 11, 0x03),     "LW   x11, 0x04(x0) (wb_data=133)")
a.add(lambda pc, l: enc_i(1, x0, 0, x0, 0x73),        "EBREAK (HALT)")

# UART Putc Subroutine
a.label("uart_putc")
a.add(lambda pc, l: enc_i(0x04, t0, 2, a5, 0x03),     "LW   a5, 0x04(t0) (UART_STATUS)")
a.add(lambda pc, l: enc_b(l["uart_putc"] - pc, x0, a5, 1), "BNE a5, x0, uart_putc")
a.add(lambda pc, l: enc_s(0x00, a0, t0, 2),           "SW   a0, 0x00(t0) (UART_TX)")
a.add(lambda pc, l: enc_i(0, ra, 0, x0, 0x67),        "JALR x0, 0(ra)")

# 7. Machine-Mode AI Accelerator ISR at 0x180
a.org(0x180)
a.add(lambda pc, l: enc_i(0x342, x0, 2, s5, 0x73),    "CSRRS s5, mcause, x0")
a.add(lambda pc, l: enc_u(0x20000, t3),               "LUI  t3, 0x20000")
a.add(lambda pc, l: enc_i(4, x0, 0, t4),              "ADDI t4, x0, 4 (CLR_DONE)")
a.add(lambda pc, l: enc_s(0x00, t4, t3, 2),           "SW   t4, 0x00(t3)")
a.add(lambda pc, l: enc_i(1, x0, 0, s4),              "ADDI s4, x0, 1 (irq_flag=1)")
a.add(lambda pc, l: enc_i(0x302, x0, 0, x0, 0x73),    "MRET")

lines = [
    "module rv32_imem (",
    "    input  wire [6:0]  word_addr,",
    "    output reg  [31:0] instr",
    ");",
    "    always @(*) begin",
    "        case (word_addr)"
]
for pc_val, fn, note in a.items:
    word = fn(pc_val, a.labels)
    lines.append(f"            7'd{pc_val >> 2}: instr = 32'h{word:08X}; // 0x{pc_val:03X}: {note}")
lines += [
    "            default: instr = 32'h0000_0013;",
    "        endcase",
    "    end",
    "endmodule"
]
open("rv32_imem.v", "w").write("\n".join(lines) + "\n")
print(f"Generated rv32_imem.v with {len(a.items)} instructions (ISR at 0x180).")
