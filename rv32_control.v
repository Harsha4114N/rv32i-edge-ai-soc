module rv32_control (
    input  wire [31:0] instr,
    output reg         reg_write_en,
    output reg         mem_write_en,
    output reg         alu_a_sel,
    output reg         alu_b_sel,
    output reg  [1:0]  wb_sel,       // 00 = ALU, 01 = MMIO/DMEM, 10 = PC+4, 11 = CSR
    output reg  [2:0]  imm_sel,
    output reg  [3:0]  alu_op,
    output reg         is_branch,
    output reg         is_jal,
    output reg         is_jalr,
    output reg         is_csr,
    output wire        is_mret,
    output wire        halted
);

    wire [6:0] opcode = instr[6:0];
    wire [2:0] funct3 = instr[14:12];
    wire [6:0] funct7 = instr[31:25];

    localparam [6:0] OP_LUI    = 7'b0110111,
                     OP_AUIPC  = 7'b0010111,
                     OP_JAL    = 7'b1101111,
                     OP_JALR   = 7'b1100111,
                     OP_BRANCH = 7'b1100011,
                     OP_LOAD   = 7'b0000011,
                     OP_STORE  = 7'b0100011,
                     OP_IMM    = 7'b0010011,
                     OP_REG    = 7'b0110011,
                     OP_SYSTEM = 7'b1110011;

    assign halted  = (instr == 32'h0010_0073); // EBREAK
    assign is_mret = (instr == 32'h3020_0073); // MRET

    always @(*) begin
        reg_write_en = 1'b0;
        mem_write_en = 1'b0;
        alu_a_sel    = 1'b0;
        alu_b_sel    = 1'b0;
        wb_sel       = 2'b00;
        imm_sel      = 3'b000;
        alu_op       = 4'b0000;
        is_branch    = 1'b0;
        is_jal       = 1'b0;
        is_jalr      = 1'b0;
        is_csr       = 1'b0;

        case (opcode)
            OP_LUI: begin
                reg_write_en = 1'b1;
                alu_b_sel    = 1'b1;
                imm_sel      = 3'b011;
                alu_op       = 4'b1010;
            end
            OP_AUIPC: begin
                reg_write_en = 1'b1;
                alu_a_sel    = 1'b1;
                alu_b_sel    = 1'b1;
                imm_sel      = 3'b011;
                alu_op       = 4'b0000;
            end
            OP_JAL: begin
                reg_write_en = 1'b1;
                wb_sel       = 2'b10;
                imm_sel      = 3'b100;
                is_jal       = 1'b1;
            end
            OP_JALR: begin
                reg_write_en = 1'b1;
                wb_sel       = 2'b10;
                imm_sel      = 3'b000;
                is_jalr      = 1'b1;
            end
            OP_BRANCH: begin
                imm_sel   = 3'b010;
                is_branch = 1'b1;
            end
            OP_LOAD: begin
                reg_write_en = 1'b1;
                alu_b_sel    = 1'b1;
                wb_sel       = 2'b01;
                imm_sel      = 3'b000;
                alu_op       = 4'b0000;
            end
            OP_STORE: begin
                mem_write_en = 1'b1;
                alu_b_sel    = 1'b1;
                imm_sel      = 3'b001;
                alu_op       = 4'b0000;
            end
            OP_IMM: begin
                reg_write_en = 1'b1;
                alu_b_sel    = 1'b1;
                imm_sel      = 3'b000;
                case (funct3)
                    3'b000: alu_op = 4'b0000;
                    3'b010: alu_op = 4'b0101;
                    3'b011: alu_op = 4'b0110;
                    3'b100: alu_op = 4'b0100;
                    3'b110: alu_op = 4'b0011;
                    3'b111: alu_op = 4'b0010;
                    3'b001: alu_op = 4'b0111;
                    3'b101: alu_op = funct7[5] ? 4'b1001 : 4'b1000;
                    default: alu_op = 4'b0000;
                endcase
            end
            OP_REG: begin
                reg_write_en = 1'b1;
                case (funct3)
                    3'b000: alu_op = funct7[5] ? 4'b0001 : 4'b0000;
                    3'b001: alu_op = 4'b0111;
                    3'b010: alu_op = 4'b0101;
                    3'b011: alu_op = 4'b0110;
                    3'b100: alu_op = 4'b0100;
                    3'b101: alu_op = funct7[5] ? 4'b1001 : 4'b1000;
                    3'b110: alu_op = 4'b0011;
                    3'b111: alu_op = 4'b0010;
                    default: alu_op = 4'b0000;
                endcase
            end
            OP_SYSTEM: begin
                if (funct3 != 3'b000) begin
                    reg_write_en = 1'b1;
                    wb_sel       = 2'b11; // CSR read value
                    is_csr       = 1'b1;
                end
            end
            default: reg_write_en = 1'b0;
        endcase
    end

endmodule
