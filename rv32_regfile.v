module rv32_regfile (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        write_en,
    input  wire [4:0]  write_addr,
    input  wire [31:0] write_data,
    input  wire [4:0]  read_addr_1,
    input  wire [4:0]  read_addr_2,
    output wire [31:0] read_data_1,
    output wire [31:0] read_data_2
);

    reg [31:0] regs [1:31];
    integer i;

    always @(posedge clk) begin
        if (!rst_n) begin
            for (i = 1; i <= 31; i = i + 1)
                regs[i] <= 32'h0000_0000;
        end else if (write_en && (write_addr != 5'd0)) begin
            regs[write_addr] <= write_data;
        end
    end

    assign read_data_1 = (read_addr_1 == 5'd0) ? 32'h0000_0000 : regs[read_addr_1];
    assign read_data_2 = (read_addr_2 == 5'd0) ? 32'h0000_0000 : regs[read_addr_2];

endmodule
