module rv32_imem (
    input  wire [6:0]  word_addr,
    output reg  [31:0] instr
);
    always @(*) begin
        case (word_addr)
            7'd0: instr = 32'h18000293; // 0x000: ADDI t0, x0, 0x180
            7'd1: instr = 32'h30529073; // 0x004: CSRRW mtvec, t0
            7'd2: instr = 32'h000102B7; // 0x008: LUI  t0, 0x00010 (mie.AIE)
            7'd3: instr = 32'h30429073; // 0x00C: CSRRW mie, t0
            7'd4: instr = 32'h00800293; // 0x010: ADDI t0, x0, 8 (mstatus.MIE)
            7'd5: instr = 32'h30029073; // 0x014: CSRRW mstatus, t0
            7'd6: instr = 32'h100002B7; // 0x018: LUI  t0, 0x10000
            7'd7: instr = 32'h0A500313; // 0x01C: ADDI t1, x0, 0xA5
            7'd8: instr = 32'h0062A823; // 0x020: SW   t1, 0x10(t0) (SPI_TX)
            7'd9: instr = 32'h00000013; // 0x024: NOP
            7'd10: instr = 32'h0142A383; // 0x028: LW   t2, 0x14(t0) (SPI_STATUS)
            7'd11: instr = 32'hFE039EE3; // 0x02C: BNE t2, x0, spi_wait
            7'd12: instr = 32'h0182A903; // 0x030: LW   s2, 0x18(t0) (SPI_RX=20)
            7'd13: instr = 32'h0CFB1337; // 0x034: LUI  t1, 0x0CFB1
            7'd14: instr = 32'hA0030313; // 0x038: ADDI t1, t1, -0x600
            7'd15: instr = 32'h012369B3; // 0x03C: OR   s3, t1, s2 (0x0CFB0A14)
            7'd16: instr = 32'h061003B7; // 0x040: LUI  t2, 0x06100
            7'd17: instr = 32'hC0838393; // 0x044: ADDI t2, t2, -0x3F8 (0x060FFC08)
            7'd18: instr = 32'h200002B7; // 0x048: LUI  t0, 0x20000 (AI_ACCEL)
            7'd19: instr = 32'h0D32A023; // 0x04C: SW   s3, 0xC0(t0) (ACT_MEM[0])
            7'd20: instr = 32'h0C72A223; // 0x050: SW   t2, 0xC4(t0) (ACT_MEM[1])
            7'd21: instr = 32'h01010337; // 0x054: LUI  t1, 0x01010
            7'd22: instr = 32'h20130313; // 0x058: ADDI t1, t1, 0x201
            7'd23: instr = 32'h010103B7; // 0x05C: LUI  t2, 0x01010
            7'd24: instr = 32'h10138393; // 0x060: ADDI t2, t2, 0x101
            7'd25: instr = 32'h0862A023; // 0x064: SW   t1, 0x80(t0) (WGT_MEM[0])
            7'd26: instr = 32'h0872A223; // 0x068: SW   t2, 0x84(t0) (WGT_MEM[1])
            7'd27: instr = 32'h00200313; // 0x06C: ADDI t1, x0, 2 (VEC_LEN=2)
            7'd28: instr = 32'h0062A223; // 0x070: SW   t1, 0x04(t0)
            7'd29: instr = 32'hFD800313; // 0x074: ADDI t1, x0, -40 (BIAS=-40)
            7'd30: instr = 32'h0062A423; // 0x078: SW   t1, 0x08(t0)
            7'd31: instr = 32'h00100313; // 0x07C: ADDI t1, x0, 1 (SHIFT=1)
            7'd32: instr = 32'h0062A623; // 0x080: SW   t1, 0x0C(t0)
            7'd33: instr = 32'h00000A13; // 0x084: ADDI s4, x0, 0 (irq_flag=0)
            7'd34: instr = 32'h00300313; // 0x088: ADDI t1, x0, 3 (GO|IRQ_EN)
            7'd35: instr = 32'h0062A023; // 0x08C: SW   t1, 0x00(t0) (CTRL)
            7'd36: instr = 32'h000A0063; // 0x090: BEQ s4, x0, wait_c0
            7'd37: instr = 32'h0102A403; // 0x094: LW   s0, 0x10(t0) (OUT_VAL=16)
            7'd38: instr = 32'h03FE0337; // 0x098: LUI  t1, 0x03FE0
            7'd39: instr = 32'h30430313; // 0x09C: ADDI t1, t1, 0x304
            7'd40: instr = 32'h020503B7; // 0x0A0: LUI  t2, 0x02050
            7'd41: instr = 32'hD0238393; // 0x0A4: ADDI t2, t2, -0x2FE
            7'd42: instr = 32'h0862A023; // 0x0A8: SW   t1, 0x80(t0) (WGT_MEM[0])
            7'd43: instr = 32'h0872A223; // 0x0AC: SW   t2, 0x84(t0) (WGT_MEM[1])
            7'd44: instr = 32'h00A00313; // 0x0B0: ADDI t1, x0, 10 (BIAS=10)
            7'd45: instr = 32'h0062A423; // 0x0B4: SW   t1, 0x08(t0)
            7'd46: instr = 32'h00000A13; // 0x0B8: ADDI s4, x0, 0 (irq_flag=0)
            7'd47: instr = 32'h00300313; // 0x0BC: ADDI t1, x0, 3 (GO|IRQ_EN)
            7'd48: instr = 32'h0062A023; // 0x0C0: SW   t1, 0x00(t0) (CTRL)
            7'd49: instr = 32'h000A0063; // 0x0C4: BEQ s4, x0, wait_c1
            7'd50: instr = 32'h0102A483; // 0x0C8: LW   s1, 0x10(t0) (OUT_VAL=133)
            7'd51: instr = 32'h00802023; // 0x0CC: SW   s0, 0x00(x0) (DMEM[0]=16)
            7'd52: instr = 32'h00902223; // 0x0D0: SW   s1, 0x04(x0) (DMEM[1]=133)
            7'd53: instr = 32'h100002B7; // 0x0D4: LUI  t0, 0x10000 (UART)
            7'd54: instr = 32'h04100513; // 0x0D8: ADDI a0, x0, 65
            7'd55: instr = 32'h038000EF; // 0x0DC: JAL ra, uart_putc
            7'd56: instr = 32'h04900513; // 0x0E0: ADDI a0, x0, 73
            7'd57: instr = 32'h030000EF; // 0x0E4: JAL ra, uart_putc
            7'd58: instr = 32'h03A00513; // 0x0E8: ADDI a0, x0, 58
            7'd59: instr = 32'h028000EF; // 0x0EC: JAL ra, uart_putc
            7'd60: instr = 32'h0084C663; // 0x0F0: BLT s1, s0, class0
            7'd61: instr = 32'h03100513; // 0x0F4: ADDI a0, x0, '1'
            7'd62: instr = 32'h008000EF; // 0x0F8: JAL  ra, send_nl
            7'd63: instr = 32'h03000513; // 0x0FC: ADDI a0, x0, '0'
            7'd64: instr = 32'h014000EF; // 0x100: JAL  ra, uart_putc
            7'd65: instr = 32'h00A00513; // 0x104: ADDI a0, x0, '\n'
            7'd66: instr = 32'h00C000EF; // 0x108: JAL  ra, uart_putc
            7'd67: instr = 32'h00402583; // 0x10C: LW   x11, 0x04(x0) (wb_data=133)
            7'd68: instr = 32'h00100073; // 0x110: EBREAK (HALT)
            7'd69: instr = 32'h0042A783; // 0x114: LW   a5, 0x04(t0) (UART_STATUS)
            7'd70: instr = 32'hFE079EE3; // 0x118: BNE a5, x0, uart_putc
            7'd71: instr = 32'h00A2A023; // 0x11C: SW   a0, 0x00(t0) (UART_TX)
            7'd72: instr = 32'h00008067; // 0x120: JALR x0, 0(ra)
            7'd73: instr = 32'h00000013; // 0x124: NOP
            7'd74: instr = 32'h00000013; // 0x128: NOP
            7'd75: instr = 32'h00000013; // 0x12C: NOP
            7'd76: instr = 32'h00000013; // 0x130: NOP
            7'd77: instr = 32'h00000013; // 0x134: NOP
            7'd78: instr = 32'h00000013; // 0x138: NOP
            7'd79: instr = 32'h00000013; // 0x13C: NOP
            7'd80: instr = 32'h00000013; // 0x140: NOP
            7'd81: instr = 32'h00000013; // 0x144: NOP
            7'd82: instr = 32'h00000013; // 0x148: NOP
            7'd83: instr = 32'h00000013; // 0x14C: NOP
            7'd84: instr = 32'h00000013; // 0x150: NOP
            7'd85: instr = 32'h00000013; // 0x154: NOP
            7'd86: instr = 32'h00000013; // 0x158: NOP
            7'd87: instr = 32'h00000013; // 0x15C: NOP
            7'd88: instr = 32'h00000013; // 0x160: NOP
            7'd89: instr = 32'h00000013; // 0x164: NOP
            7'd90: instr = 32'h00000013; // 0x168: NOP
            7'd91: instr = 32'h00000013; // 0x16C: NOP
            7'd92: instr = 32'h00000013; // 0x170: NOP
            7'd93: instr = 32'h00000013; // 0x174: NOP
            7'd94: instr = 32'h00000013; // 0x178: NOP
            7'd95: instr = 32'h00000013; // 0x17C: NOP
            7'd96: instr = 32'h34202AF3; // 0x180: CSRRS s5, mcause, x0
            7'd97: instr = 32'h20000E37; // 0x184: LUI  t3, 0x20000
            7'd98: instr = 32'h00400E93; // 0x188: ADDI t4, x0, 4 (CLR_DONE)
            7'd99: instr = 32'h01DE2023; // 0x18C: SW   t4, 0x00(t3)
            7'd100: instr = 32'h00100A13; // 0x190: ADDI s4, x0, 1 (irq_flag=1)
            7'd101: instr = 32'h30200073; // 0x194: MRET
            default: instr = 32'h0000_0013;
        endcase
    end
endmodule
