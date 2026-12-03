module rv32_spi_master #(
    parameter HALF_PERIOD = 4
)(
    input  wire       clk,
    input  wire       rst_n,
    input  wire       tx_start,
    input  wire [7:0] tx_data,
    output reg  [7:0] rx_data,
    output wire       busy,
    output reg        spi_sclk,
    output reg        spi_mosi,
    input  wire       spi_miso,
    output reg        spi_cs_n
);

    localparam [1:0] S_IDLE = 2'b00,
                     S_LOW  = 2'b01,
                     S_HIGH = 2'b10,
                     S_DONE = 2'b11;

    reg [1:0] state;
    reg [3:0] clk_cnt;
    reg [2:0] bit_idx;
    reg [7:0] shift_tx;
    reg [7:0] shift_rx;

    assign busy = (state != S_IDLE);

    always @(posedge clk) begin
        if (!rst_n) begin
            state    <= S_IDLE;
            clk_cnt  <= 4'd0;
            bit_idx  <= 3'd7;
            shift_tx <= 8'h00;
            shift_rx <= 8'h00;
            rx_data  <= 8'h00;
            spi_sclk <= 1'b0;
            spi_mosi <= 1'b0;
            spi_cs_n <= 1'b1;
        end else begin
            case (state)
                S_IDLE: begin
                    spi_sclk <= 1'b0;
                    spi_cs_n <= 1'b1;
                    clk_cnt  <= 4'd0;
                    bit_idx  <= 3'd7;
                    if (tx_start) begin
                        shift_tx <= tx_data;
                        spi_mosi <= tx_data[7];
                        spi_cs_n <= 1'b0;
                        state    <= S_LOW;
                    end
                end

                S_LOW: begin
                    spi_sclk <= 1'b0;
                    spi_mosi <= shift_tx[bit_idx];
                    if (clk_cnt == HALF_PERIOD - 1) begin
                        clk_cnt  <= 4'd0;
                        spi_sclk <= 1'b1;
                        shift_rx <= {shift_rx[6:0], spi_miso}; // Sample on SCLK rising edge
                        state    <= S_HIGH;
                    end else begin
                        clk_cnt <= clk_cnt + 4'd1;
                    end
                end

                S_HIGH: begin
                    spi_sclk <= 1'b1;
                    if (clk_cnt == HALF_PERIOD - 1) begin
                        clk_cnt  <= 4'd0;
                        spi_sclk <= 1'b0;
                        if (bit_idx == 3'd0) begin
                            state <= S_DONE;
                        end else begin
                            bit_idx <= bit_idx - 3'd1;
                            state   <= S_LOW;
                        end
                    end else begin
                        clk_cnt <= clk_cnt + 4'd1;
                    end
                end

                S_DONE: begin
                    spi_cs_n <= 1'b1;
                    spi_mosi <= 1'b0;
                    rx_data  <= shift_rx;
                    state    <= S_IDLE;
                end
            endcase
        end
    end

endmodule
