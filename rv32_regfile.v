module rv32_regfile (
    input  wire        clk, rst_n, write_en,
    input  wire [4:0]  write_addr, read_addr_1, read_addr_2,
    input  wire [31:0] write_data,
    output wire [31:0] read_data_1, read_data_2
);
`ifdef RISCV_FORMAL_BLACKBOX_REGS
    (* anyseq *) wire [31:0] bb_rdata_1, bb_rdata_2;
    assign read_data_1 = (read_addr_1 == 5'd0) ? 32'd0 : bb_rdata_1;
    assign read_data_2 = (read_addr_2 == 5'd0) ? 32'd0 : bb_rdata_2;
`else
`ifdef RISCV_FORMAL
    (* anyconst *) wire [4:0]  tracked_reg;
    (* anyseq *)   wire [31:0] any_rdata_1, any_rdata_2;
    reg [31:0] tracked_val;
    always @(posedge clk) begin
        if (!rst_n) tracked_val <= 32'd0;
        else if (write_en && (write_addr == tracked_reg) && (tracked_reg != 5'd0))
            tracked_val <= write_data;
    end
    assign read_data_1 = (read_addr_1 == 5'd0) ? 32'd0 :
                         (read_addr_1 == tracked_reg) ? tracked_val : any_rdata_1;
    assign read_data_2 = (read_addr_2 == 5'd0) ? 32'd0 :
                         (read_addr_2 == tracked_reg) ? tracked_val : any_rdata_2;
`else
    reg [31:0] regs [1:31];
    integer i;
    always @(posedge clk) begin
        if (!rst_n) for (i = 1; i < 32; i = i + 1) regs[i] <= 32'd0;
        else if (write_en && (write_addr != 5'd0)) regs[write_addr] <= write_data;
    end
    assign read_data_1 = (read_addr_1 == 5'd0) ? 32'd0 : regs[read_addr_1];
    assign read_data_2 = (read_addr_2 == 5'd0) ? 32'd0 : regs[read_addr_2];
`endif
`endif
endmodule
