module ai_mac_accel (
    input  wire        clk,
    input  wire        rst_n,

    // Wishbone B4 Slave Interface (0x2000_0000 .. 0x2000_00FF)
    input  wire        wb_cyc_i,
    input  wire        wb_stb_i,
    input  wire        wb_we_i,
    input  wire [31:0] wb_adr_i,
    input  wire [31:0] wb_dat_i,
    output reg  [31:0] wb_dat_o,
    output wire        wb_ack_o,

    // Completion Interrupt to RV32I Core
    output wire        ai_irq
);

    localparam [1:0] S_IDLE    = 2'd0,
                     S_COMPUTE = 2'd1,
                     S_POST    = 2'd2,
                     S_DONE    = 2'd3;

    reg [1:0]         state;
    reg               irq_en;
    reg               done_flag;
    reg [4:0]         vec_len;
    reg signed [31:0] bias_reg;
    reg [4:0]         shift_reg;
    reg [4:0]         step_idx;
    reg signed [31:0] acc_reg;
    reg signed [31:0] out_reg;

    // SRAM-ready 16x32 scratchpad memories (4 signed INT8 lanes per word)
    reg [31:0] wgt_ram [0:15];
    reg [31:0] act_ram [0:15];

    wire        wb_valid = wb_cyc_i && wb_stb_i;
    wire        wb_write = wb_valid && wb_we_i;
    wire [7:0]  addr8    = wb_adr_i[7:0];
    wire [3:0]  word_idx = wb_adr_i[5:2];

    assign wb_ack_o = wb_valid;
    assign ai_irq   = irq_en && done_flag;

    // Extract 4 signed INT8 weights and 4 signed INT8 activations for current step
    wire [31:0] cur_wgt_word = wgt_ram[step_idx[3:0]];
    wire [31:0] cur_act_word = act_ram[step_idx[3:0]];

    wire signed [7:0] w0 = cur_wgt_word[7:0];
    wire signed [7:0] w1 = cur_wgt_word[15:8];
    wire signed [7:0] w2 = cur_wgt_word[23:16];
    wire signed [7:0] w3 = cur_wgt_word[31:24];

    wire signed [7:0] x0 = cur_act_word[7:0];
    wire signed [7:0] x1 = cur_act_word[15:8];
    wire signed [7:0] x2 = cur_act_word[23:16];
    wire signed [7:0] x3 = cur_act_word[31:24];

    wire signed [15:0] p0 = w0 * x0;
    wire signed [15:0] p1 = w1 * x1;
    wire signed [15:0] p2 = w2 * x2;
    wire signed [15:0] p3 = w3 * x3;

    wire signed [31:0] lane_sum = {{16{p0[15]}}, p0} +
                                  {{16{p1[15]}}, p1} +
                                  {{16{p2[15]}}, p2} +
                                  {{16{p3[15]}}, p3};

    wire signed [31:0] biased_acc  = acc_reg + bias_reg;
    wire signed [31:0] shifted_val = biased_acc >>> shift_reg;
    wire signed [31:0] relu_val    = (shifted_val < 32'sd0) ? 32'sd0 : shifted_val;

    integer r_i;
    always @(posedge clk) begin
        if (!rst_n) begin
            state     <= S_IDLE;
            irq_en    <= 1'b0;
            done_flag <= 1'b0;
            vec_len   <= 5'd1;
            bias_reg  <= 32'sd0;
            shift_reg <= 5'd0;
            step_idx  <= 5'd0;
            acc_reg   <= 32'sd0;
            out_reg   <= 32'sd0;
            for (r_i = 0; r_i < 16; r_i = r_i + 1) begin
                wgt_ram[r_i] <= 32'd0;
                act_ram[r_i] <= 32'd0;
            end
        end else begin
            if (wb_write) begin
                if (addr8 == 8'h00) begin
                    irq_en <= wb_dat_i[1];
                    if (wb_dat_i[2])
                        done_flag <= 1'b0;

                end else if (addr8 == 8'h04) begin
                    vec_len <= (wb_dat_i[4:0] == 5'd0) ? 5'd1 :
                               ((wb_dat_i[4:0] > 5'd16) ? 5'd16 : wb_dat_i[4:0]);
                end else if (addr8 == 8'h08) begin
                    bias_reg <= $signed(wb_dat_i);
                end else if (addr8 == 8'h0C) begin
                    shift_reg <= (wb_dat_i[4:0] > 5'd15) ? 5'd15 : wb_dat_i[4:0];
                end else if (addr8 >= 8'h80 && addr8 < 8'hC0) begin
                    wgt_ram[word_idx] <= wb_dat_i;
                end else if (addr8 >= 8'hC0) begin
                    act_ram[word_idx] <= wb_dat_i;
                end
            end

            case (state)
                S_IDLE: begin
                    if (wb_write && (addr8 == 8'h00) && wb_dat_i[0]) begin
                        done_flag <= 1'b0;
                        step_idx  <= 5'd0;
                        acc_reg   <= 32'sd0;
                        state     <= S_COMPUTE;
                    end
                end
                S_COMPUTE: begin
                    acc_reg <= acc_reg + lane_sum;
                    if (step_idx + 5'd1 >= vec_len)
                        state <= S_POST;
                    else
                        step_idx <= step_idx + 5'd1;
                end
                S_POST: begin
                    out_reg   <= relu_val;
                    done_flag <= 1'b1;
                    state     <= S_DONE;
                end
                S_DONE: begin
                    if (wb_write && (addr8 == 8'h00) && wb_dat_i[0]) begin
                        done_flag <= 1'b0;
                        step_idx  <= 5'd0;
                        acc_reg   <= 32'sd0;
                        state     <= S_COMPUTE;
                    end else if (!done_flag) begin
                        state <= S_IDLE;
                    end
                end
                default: state <= S_IDLE;
            endcase
        end
    end

    always @(*) begin
        case (addr8)
            8'h00:   wb_dat_o = {29'd0, done_flag, irq_en, (state == S_COMPUTE || state == S_POST)};
            8'h04:   wb_dat_o = {27'd0, vec_len};
            8'h08:   wb_dat_o = bias_reg;
            8'h0C:   wb_dat_o = {27'd0, shift_reg};
            8'h10:   wb_dat_o = out_reg;
            default: wb_dat_o = 32'h0000_0000;
        endcase
    end

endmodule
