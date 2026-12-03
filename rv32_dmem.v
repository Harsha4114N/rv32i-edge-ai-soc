module rv32_dmem (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        mem_write_en,
    input  wire [3:0]  word_addr,
    input  wire [31:0] write_data,
    output wire [31:0] read_data
);

    reg [31:0] mem [0:15];
    integer i;

    always @(posedge clk) begin
        if (!rst_n) begin
            for (i = 0; i < 16; i = i + 1)
                mem[i] <= 32'h0000_0000;
        end else if (mem_write_en) begin
            mem[word_addr] <= write_data;
        end
    end

    assign read_data = mem[word_addr];

endmodule
