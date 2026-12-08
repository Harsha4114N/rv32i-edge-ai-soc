module rv32_dmem (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        mem_write_en,
    input  wire [3:0]  byte_sel,
    input  wire [3:0]  word_addr,
    input  wire [31:0] write_data,
    output wire [31:0] read_data
);
    reg [31:0] mem [0:15];
    integer i;
    always @(posedge clk) begin
        if (!rst_n) begin
            for (i = 0; i < 16; i = i + 1) mem[i] <= 32'd0;
        end else if (mem_write_en) begin
            if (byte_sel[0]) mem[word_addr][7:0]   <= write_data[7:0];
            if (byte_sel[1]) mem[word_addr][15:8]  <= write_data[15:8];
            if (byte_sel[2]) mem[word_addr][23:16] <= write_data[23:16];
            if (byte_sel[3]) mem[word_addr][31:24] <= write_data[31:24];
        end
    end
    assign read_data = mem[word_addr];
endmodule
