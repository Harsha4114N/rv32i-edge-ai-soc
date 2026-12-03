`timescale 1ns / 1ps

module tb_rv32_soc;

    reg         clk;
    reg         rst_n;
    reg         ext_irq;
    wire [31:0] pc;
    wire [31:0] wb_data;
    wire        uart_tx;
    wire        uart_busy;
    wire        spi_sclk;
    wire        spi_mosi;
    reg         spi_miso;
    wire        spi_cs_n;
    wire        halted;

    rv32_soc_top uut (
        .clk       (clk),
        .rst_n     (rst_n),
        .ext_irq   (ext_irq),
        .pc        (pc),
        .wb_data   (wb_data),
        .uart_tx   (uart_tx),
        .uart_busy (uart_busy),
        .spi_sclk  (spi_sclk),
        .spi_mosi  (spi_mosi),
        .spi_miso  (spi_miso),
        .spi_cs_n  (spi_cs_n),
        .halted    (halted)
    );

    initial clk = 1'b0;
    always #5 clk = ~clk;

    // Behavioral Mode-0 SPI Slave Device (Captures MOSI command, returns 0x3C on MISO)
    reg [7:0] slave_rx_cmd;
    reg [7:0] slave_tx_shift;
    integer   spi_bit_cnt;

    always @(negedge spi_cs_n) begin
        slave_tx_shift = 8'h3C;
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
            $display("[SPI SLAVE @ %0t ns] Received MOSI cmd=0x%02h, Returned MISO data=0x3C",
                     $time, slave_rx_cmd);
    end

    // 8N1 UART Serial Monitor
    reg [7:0] rx_msg [0:15];
    integer   rx_count;
    integer   bit_i;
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
                    $display("[UART RX @ %0t ns] IRQ Telemetry Byte %0d: 0x%02h ('%c')",
                             $time, rx_count, rx_byte, rx_byte);
                    rx_count = rx_count + 1;
                end
            end
        end
    end

    integer cycles;

    initial begin
        $dumpfile("rv32_soc.vcd");
        $dumpvars(0, tb_rv32_soc);

        ext_irq  = 1'b0;
        spi_miso = 1'b0;
        rst_n    = 1'b0;
        repeat (2) @(negedge clk);
        rst_n    = 1'b1;

        cycles = 0;
        while (!halted && cycles < 1500) begin
            @(negedge clk);
            cycles = cycles + 1;
            if (cycles == 350) begin
                $display("[TB @ %0t ns] Asserting external hardware interrupt (ext_irq=1)", $time);
                ext_irq = 1'b1;
            end
        end

        if (!halted) begin
            $display("ERROR: RV32I SoC failed to reach EBREAK HALT within 1500 cycles");
            $finish;
        end

        // Advance 1 cycle so final LW in MEM commits to WB
        @(negedge clk);

        if (slave_rx_cmd !== 8'h9F || wb_data !== 32'h0000_003C) begin
            $display("ERROR: SPI/DMEM readback mismatch (cmd=0x%02h, wb_data=0x%08h)",
                     slave_rx_cmd, wb_data);
            $finish;
        end

        if (rx_count !== 2 || rx_msg[0] !== "T" || rx_msg[1] !== "E") begin
            $display("ERROR: Expected UART IRQ telemetry 'T' then 'E', got %0d bytes", rx_count);
            $finish;
        end

        $display("SUCCESS: 4-Stage RV32I SoC passed SPI (0x9F->0x3C), Timer IRQ ('T'), External IRQ ('E'), and MRET in %0d cycles!",
                 cycles);
        $finish;
    end

endmodule
