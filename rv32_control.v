module rv32_control (
    input  wire [31:0] instr,
    output reg         reg_write_en, mem_write_en, alu_a_sel, alu_b_sel,
    output reg  [1:0]  wb_sel,
    output reg  [2:0]  imm_sel,
    output reg  [3:0]  alu_op,
    output reg         is_branch, is_jal, is_jalr, is_csr,
    output wire        is_mret, halted,
    output reg         uses_rs1, uses_rs2, illegal_insn
);
    wire [6:0] opcode = instr[6:0];
    wire [2:0] funct3 = instr[14:12];
    wire [6:0] funct7 = instr[31:25];

    assign halted  = (instr == 32'h0010_0073);
    assign is_mret = (instr == 32'h3020_0073);

    always @(*) begin
        reg_write_en = 0; mem_write_en = 0; alu_a_sel = 0; alu_b_sel = 0;
        wb_sel = 0; imm_sel = 0; alu_op = 0;
        is_branch = 0; is_jal = 0; is_jalr = 0; is_csr = 0;
        uses_rs1 = 0; uses_rs2 = 0; illegal_insn = 0;
        case (opcode)
            7'b0110111: begin reg_write_en = 1; alu_b_sel = 1; imm_sel = 3'd3; alu_op = 4'd10; end
            7'b0010111: begin reg_write_en = 1; alu_a_sel = 1; alu_b_sel = 1; imm_sel = 3'd3; end
            7'b1101111: begin reg_write_en = 1; wb_sel = 2'd2; imm_sel = 3'd4; is_jal = 1; end
            7'b1100111: begin reg_write_en = 1; wb_sel = 2'd2; is_jalr = 1; uses_rs1 = 1; if (funct3 != 0) illegal_insn = 1; end
            7'b1100011: begin imm_sel = 3'd2; is_branch = 1; uses_rs1 = 1; uses_rs2 = 1; if (funct3[2:1] == 2'b01) illegal_insn = 1; end
            7'b0000011: begin reg_write_en = 1; alu_b_sel = 1; wb_sel = 2'd1; uses_rs1 = 1; if (funct3 == 3'd3 || funct3 >= 3'd6) illegal_insn = 1; end
            7'b0100011: begin mem_write_en = 1; alu_b_sel = 1; imm_sel = 3'd1; uses_rs1 = 1; uses_rs2 = 1; if (funct3 > 3'd2) illegal_insn = 1; end
            7'b0010011: begin
                reg_write_en = 1; alu_b_sel = 1; uses_rs1 = 1;
                case (funct3)
                    3'd0: alu_op = 4'd0; 3'd2: alu_op = 4'd5; 3'd3: alu_op = 4'd6;
                    3'd4: alu_op = 4'd4; 3'd6: alu_op = 4'd3; 3'd7: alu_op = 4'd2;
                    3'd1: begin alu_op = 4'd7; if (funct7 != 0) illegal_insn = 1; end
                    3'd5: begin alu_op = funct7[5] ? 4'd9 : 4'd8; if (funct7 != 0 && funct7 != 7'h20) illegal_insn = 1; end
                endcase
            end
            7'b0110011: begin
                reg_write_en = 1; uses_rs1 = 1; uses_rs2 = 1;
                if (funct7 != 0 && !(funct7 == 7'h20 && (funct3 == 3'd0 || funct3 == 3'd5))) illegal_insn = 1;
                case (funct3)
                    3'd0: alu_op = funct7[5] ? 4'd1 : 4'd0;
                    3'd1: alu_op = 4'd7; 3'd2: alu_op = 4'd5; 3'd3: alu_op = 4'd6;
                    3'd4: alu_op = 4'd4; 3'd5: alu_op = funct7[5] ? 4'd9 : 4'd8;
                    3'd6: alu_op = 4'd3; 3'd7: alu_op = 4'd2;
                endcase
            end
            7'b0001111: begin if (funct3 != 0) illegal_insn = 1; end
            7'b1110011: begin
                if (funct3 != 0) begin
                    if (funct3 == 3'd4) illegal_insn = 1;
                    else begin reg_write_en = 1; wb_sel = 2'd3; is_csr = 1; uses_rs1 = !funct3[2]; end
                end else if (instr != 32'h0000_0073 && !halted && !is_mret) illegal_insn = 1;
            end
            default: illegal_insn = 1;
        endcase
    end
endmodule
