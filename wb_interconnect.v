module wb_interconnect (
    input  wire        m_cyc_i,
    input  wire        m_stb_i,
    input  wire        m_we_i,
    input  wire [31:0] m_adr_i,
    input  wire [31:0] m_dat_i,
    output reg  [31:0] m_dat_o,
    output reg         m_ack_o,

    output wire        s0_cyc_o, s0_stb_o, s0_we_o,
    output wire [31:0] s0_adr_o, s0_dat_o,
    input  wire [31:0] s0_dat_i,
    input  wire        s0_ack_i,

    output wire        s1_cyc_o, s1_stb_o, s1_we_o,
    output wire [31:0] s1_adr_o, s1_dat_o,
    input  wire [31:0] s1_dat_i,
    input  wire        s1_ack_i,

    output wire        s2_cyc_o, s2_stb_o, s2_we_o,
    output wire [31:0] s2_adr_o, s2_dat_o,
    input  wire [31:0] s2_dat_i,
    input  wire        s2_ack_i,

    output wire        s3_cyc_o, s3_stb_o, s3_we_o,
    output wire [31:0] s3_adr_o, s3_dat_o,
    input  wire [31:0] s3_dat_i,
    input  wire        s3_ack_i,

    output wire        s4_cyc_o, s4_stb_o, s4_we_o,
    output wire [31:0] s4_adr_o, s4_dat_o,
    input  wire [31:0] s4_dat_i,
    input  wire        s4_ack_i
);

    wire sel_s0 = (m_adr_i[31:28] == 4'h0);
    wire sel_s1 = (m_adr_i[31:28] == 4'h1) && (m_adr_i[7:4] == 4'h0);
    wire sel_s2 = (m_adr_i[31:28] == 4'h1) && (m_adr_i[7:4] == 4'h1);
    wire sel_s3 = (m_adr_i[31:28] == 4'h1) && (m_adr_i[7:4] == 4'h2);
    wire sel_s4 = (m_adr_i[31:28] == 4'h2);

    assign s0_adr_o = m_adr_i; assign s0_we_o = m_we_i; assign s0_dat_o = m_dat_i;
    assign s1_adr_o = m_adr_i; assign s1_we_o = m_we_i; assign s1_dat_o = m_dat_i;
    assign s2_adr_o = m_adr_i; assign s2_we_o = m_we_i; assign s2_dat_o = m_dat_i;
    assign s3_adr_o = m_adr_i; assign s3_we_o = m_we_i; assign s3_dat_o = m_dat_i;
    assign s4_adr_o = m_adr_i; assign s4_we_o = m_we_i; assign s4_dat_o = m_dat_i;

    assign s0_cyc_o = m_cyc_i && sel_s0; assign s0_stb_o = m_stb_i && sel_s0;
    assign s1_cyc_o = m_cyc_i && sel_s1; assign s1_stb_o = m_stb_i && sel_s1;
    assign s2_cyc_o = m_cyc_i && sel_s2; assign s2_stb_o = m_stb_i && sel_s2;
    assign s3_cyc_o = m_cyc_i && sel_s3; assign s3_stb_o = m_stb_i && sel_s3;
    assign s4_cyc_o = m_cyc_i && sel_s4; assign s4_stb_o = m_stb_i && sel_s4;

    always @(*) begin
        if (sel_s0) begin
            m_dat_o = s0_dat_i; m_ack_o = s0_ack_i;
        end else if (sel_s1) begin
            m_dat_o = s1_dat_i; m_ack_o = s1_ack_i;
        end else if (sel_s2) begin
            m_dat_o = s2_dat_i; m_ack_o = s2_ack_i;
        end else if (sel_s3) begin
            m_dat_o = s3_dat_i; m_ack_o = s3_ack_i;
        end else if (sel_s4) begin
            m_dat_o = s4_dat_i; m_ack_o = s4_ack_i;
        end else begin
            m_dat_o = 32'h0000_0000; m_ack_o = m_stb_i;
        end
    end

endmodule
