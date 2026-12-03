module rv32_soc_top (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        ext_irq,
    output wire [31:0] pc,
    output wire [31:0] wb_data,
    output wire        uart_tx,
    output wire        uart_busy,
    output wire        spi_sclk,
    output wire        spi_mosi,
    input  wire        spi_miso,
    output wire        spi_cs_n,
    output wire        halted
);

    wire        m_cyc, m_stb, m_we, m_ack;
    wire [31:0] m_adr, m_dat_w, m_dat_r;

    wire        s0_cyc, s0_stb, s0_we, s0_ack;
    wire [31:0] s0_adr, s0_dat_w, s0_dat_r;

    wire        s1_cyc, s1_stb, s1_we, s1_ack;
    wire [31:0] s1_adr, s1_dat_w, s1_dat_r;

    wire        s2_cyc, s2_stb, s2_we, s2_ack;
    wire [31:0] s2_adr, s2_dat_w, s2_dat_r;

    wire        s3_cyc, s3_stb, s3_we, s3_ack;
    wire [31:0] s3_adr, s3_dat_w, s3_dat_r;

    wire        s4_cyc, s4_stb, s4_we, s4_ack;
    wire [31:0] s4_adr, s4_dat_w, s4_dat_r;

    reg  [31:0] timer_cnt;
    reg  [31:0] timer_cmp;
    wire        timer_irq = (timer_cmp != 32'd0) && (timer_cnt >= timer_cmp);
    wire        ai_irq;

    rv32_core_wb u_core (
        .clk       (clk),       .rst_n     (rst_n),
        .ext_irq   (ext_irq),   .timer_irq (timer_irq), .ai_irq    (ai_irq),
        .pc        (pc),        .wb_data   (wb_data),   .halted    (halted),
        .wb_cyc_o  (m_cyc),     .wb_stb_o  (m_stb),     .wb_we_o   (m_we),
        .wb_adr_o  (m_adr),     .wb_dat_o  (m_dat_w),   .wb_dat_i  (m_dat_r),
        .wb_ack_i  (m_ack)
    );

    wb_interconnect u_bus (
        .m_cyc_i  (m_cyc),  .m_stb_i  (m_stb),  .m_we_i   (m_we),
        .m_adr_i  (m_adr),  .m_dat_i  (m_dat_w),.m_dat_o  (m_dat_r),.m_ack_o  (m_ack),
        .s0_cyc_o (s0_cyc), .s0_stb_o (s0_stb), .s0_we_o  (s0_we),
        .s0_adr_o (s0_adr), .s0_dat_o (s0_dat_w),.s0_dat_i (s0_dat_r),.s0_ack_i (s0_ack),
        .s1_cyc_o (s1_cyc), .s1_stb_o (s1_stb), .s1_we_o  (s1_we),
        .s1_adr_o (s1_adr), .s1_dat_o (s1_dat_w),.s1_dat_i (s1_dat_r),.s1_ack_i (s1_ack),
        .s2_cyc_o (s2_cyc), .s2_stb_o (s2_stb), .s2_we_o  (s2_we),
        .s2_adr_o (s2_adr), .s2_dat_o (s2_dat_w),.s2_dat_i (s2_dat_r),.s2_ack_i (s2_ack),
        .s3_cyc_o (s3_cyc), .s3_stb_o (s3_stb), .s3_we_o  (s3_we),
        .s3_adr_o (s3_adr), .s3_dat_o (s3_dat_w),.s3_dat_i (s3_dat_r),.s3_ack_i (s3_ack),
        .s4_cyc_o (s4_cyc), .s4_stb_o (s4_stb), .s4_we_o  (s4_we),
        .s4_adr_o (s4_adr), .s4_dat_o (s4_dat_w),.s4_dat_i (s4_dat_r),.s4_ack_i (s4_ack)
    );

    rv32_dmem u_dmem (
        .clk          (clk),
        .rst_n        (rst_n),
        .mem_write_en (s0_cyc && s0_stb && s0_we),
        .word_addr    (s0_adr[5:2]),
        .write_data   (s0_dat_w),
        .read_data    (s0_dat_r)
    );
    assign s0_ack = s0_stb;

    rv32_uart_tx #(.CLKS_PER_BIT(16)) u_uart (
        .clk      (clk),
        .rst_n    (rst_n),
        .tx_start (s1_cyc && s1_stb && s1_we && (s1_adr[3:0] == 4'h0)),
        .tx_data  (s1_dat_w[7:0]),
        .tx       (uart_tx),
        .busy     (uart_busy)
    );
    assign s1_dat_r = {31'd0, uart_busy};
    assign s1_ack   = s1_stb;

    wire [7:0] spi_rx_data;
    wire       spi_busy;
    rv32_spi_master #(.HALF_PERIOD(4)) u_spi (
        .clk      (clk),
        .rst_n    (rst_n),
        .tx_start (s2_cyc && s2_stb && s2_we && (s2_adr[3:0] == 4'h0)),
        .tx_data  (s2_dat_w[7:0]),
        .rx_data  (spi_rx_data),
        .busy     (spi_busy),
        .spi_sclk (spi_sclk),
        .spi_mosi (spi_mosi),
        .spi_miso (spi_miso),
        .spi_cs_n (spi_cs_n)
    );
    assign s2_dat_r = (s2_adr[3:0] == 4'h4) ? {31'd0, spi_busy} : {24'd0, spi_rx_data};
    assign s2_ack   = s2_stb;

    wire timer_cmp_we = s3_cyc && s3_stb && s3_we && (s3_adr[3:0] == 4'h0);
    wire timer_cnt_we = s3_cyc && s3_stb && s3_we && (s3_adr[3:0] == 4'h4);

    always @(posedge clk) begin
        if (!rst_n) begin
            timer_cnt <= 32'd0;
            timer_cmp <= 32'd0;
        end else begin
            if (timer_cnt_we) timer_cnt <= s3_dat_w;
            else              timer_cnt <= timer_cnt + 32'd1;
            if (timer_cmp_we) timer_cmp <= s3_dat_w;
        end
    end
    assign s3_dat_r = (s3_adr[3:0] == 4'h0) ? timer_cmp : timer_cnt;
    assign s3_ack   = s3_stb;

    ai_mac_accel u_ai_mac (
        .clk      (clk),
        .rst_n    (rst_n),
        .wb_cyc_i (s4_cyc),
        .wb_stb_i (s4_stb),
        .wb_we_i  (s4_we),
        .wb_adr_i (s4_adr),
        .wb_dat_i (s4_dat_w),
        .wb_dat_o (s4_dat_r),
        .wb_ack_o (s4_ack),
        .ai_irq   (ai_irq)
    );

endmodule
