`timescale 1ns / 1ps

module tb_rv32_ai_soc;

    reg         clk, rst_n, ext_irq;
    wire [31:0] pc, wb_data;
    wire        uart_tx, uart_busy;
    wire        spi_sclk, spi_mosi, spi_cs_n, halted;
    reg         spi_miso;

    rv32_soc_top uut (
        .clk       (clk),      .rst_n     (rst_n),    .ext_irq   (ext_irq),
        .pc        (pc),       .wb_data   (wb_data),
        .uart_tx   (uart_tx),  .uart_busy (uart_busy),
        .spi_sclk  (spi_sclk), .spi_mosi  (spi_mosi), .spi_miso  (spi_miso),
        .spi_cs_n  (spi_cs_n), .halted    (halted)
    );

    initial clk = 1'b0;
    always #5 clk = ~clk;

    // Mode-0 SPI Sensor Slave (Receives 0xA5 command, returns sensor byte 0x14 = +20)
    reg [7:0] slave_rx_cmd, slave_tx_shift;
    integer   spi_bit_cnt;

    always @(negedge spi_cs_n) begin
        slave_tx_shift = 8'h14;
        slave_rx_cmd   = 8'h00;
        spi_bit_cnt    = 0;
        spi_miso       = slave_tx_shift[7];
    end

    always @(posedge spi_sclk) begin
        if (!spi_cs_n) begin
            slave_rx_cmd = {slave_rx_cmd[6:0], spi_mosi};
            spi_bit_cnt  = spi_bit_cnt + 1;
        end
    end

    always @(negedge spi_sclk) begin
        if (!spi_cs_n) begin
            slave_tx_shift = {slave_tx_shift[6:0], 1'b0};
            spi_miso       = slave_tx_shift[7];
        end
    end

    always @(posedge spi_cs_n) begin
        if (spi_bit_cnt == 8)
            $display("[SPI SENSOR @ %0t ns] Received cmd=0x%02h, Returned INT8 sample=0x14 (+20)",
                     $time, slave_rx_cmd);
    end

    // 8N1 UART Serial Monitor (16 clocks per bit)
    reg [7:0] rx_msg [0:15];
    integer   rx_count, bit_i;
    reg [7:0] rx_byte;

    initial begin
        rx_count = 0;
        @(posedge rst_n);
        forever begin
            @(negedge uart_tx);
            repeat (8) @(posedge clk);
            if (uart_tx === 1'b0) begin
                for (bit_i = 0; bit_i < 8; bit_i = bit_i + 1) begin
                    repeat (16) @(posedge clk);
                    rx_byte[bit_i] = uart_tx;
                end
                repeat (16) @(posedge clk);
                if (uart_tx === 1'b1) begin
                    rx_msg[rx_count] = rx_byte;
                    $display("[UART RX @ %0t ns] Byte %0d: 0x%02h ('%c')",
                             $time, rx_count, rx_byte, (rx_byte == 8'h0A) ? "." : rx_byte);
                    rx_count = rx_count + 1;
                end
            end
        end
    end

    integer cycles;

    initial begin
        ext_irq  = 1'b0;
        spi_miso = 1'b0;
        rst_n    = 1'b0;
        repeat (2) @(negedge clk);
        rst_n    = 1'b1;

        cycles = 0;
        while (!halted && cycles < 3000) begin
            @(negedge clk);
            cycles = cycles + 1;
        end

        if (!halted) begin
            $display("ERROR: Edge-AI SoC timed out at PC=0x%08h (halted=%b)", pc, halted);
            $finish;
        end

        while (uart_busy) @(negedge clk);
        repeat (20) @(negedge clk);

        if (slave_rx_cmd !== 8'hA5 || wb_data !== 32'd133) begin
            $display("ERROR: Inference mismatch (spi_cmd=0x%02h, wb_data=%0d)", slave_rx_cmd, wb_data);
            $finish;
        end

        if (rx_count !== 5 || rx_msg[0] !== "A" || rx_msg[1] !== "I" ||
            rx_msg[2] !== ":" || rx_msg[3] !== "1" || rx_msg[4] !== 8'h0A) begin
            $display("ERROR: Expected UART output 'AI:1\\n', got %0d bytes", rx_count);
            $finish;
        end

        $display("SUCCESS: Edge-AI RV32I SoC passed SPI capture (0x14), 2x INT8 MAC+ReLU IRQs (16 vs 133), and UART 'AI:1' in %0d cycles!",
                 cycles);
        $finish;
    end

endmodule
