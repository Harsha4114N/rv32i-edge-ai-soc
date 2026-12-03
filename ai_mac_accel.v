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

    // v2.0: 2-Stage Pipelined 8-Lane INT8 NPU
    localparam [2:0] S_IDLE    = 3'd0,
                     S_COMPUTE = 3'd1,
                     S_DRAIN   = 3'd2,
                     S_POST    = 3'd3,
                     S_DONE    = 3'd4;

    reg [2:0]         state;
    reg               irq_en;
    reg               done_flag;
    reg [4:0]         vec_len;
    reg signed [31:0] bias_reg;
    reg [4:0]         shift_reg;
    reg [2:0]         pair_idx;
    reg               pipe_valid;
    reg signed [31:0] acc_reg;
    reg signed [31:0] out_reg;

    // Dual-banked (Even/Odd) scratchpads: 64-bit (8x INT8) read bandwidth/cycle
    reg [31:0] wgt_even [0:7];
    reg [31:0] wgt_odd  [0:7];
    reg [31:0] act_even [0:7];
    reg [31:0] act_odd  [0:7];

    // Stage 1 -> Stage 2 pipeline registers (8 x 16-bit signed products)
    reg signed [15:0] prod_reg [0:7];

    wire        wb_valid = wb_cyc_i && wb_stb_i;
    wire        wb_write = wb_valid && wb_we_i;
    wire [7:0]  addr8    = wb_adr_i[7:0];
    wire [2:0]  bank_idx = wb_adr_i[5:3];
    wire        bank_odd = wb_adr_i[2];

    assign wb_ack_o = wb_valid;
    assign ai_irq   = irq_en && done_flag;

    wire [4:0] vec_len_plus1 = vec_len + 5'd1;
    wire [3:0] num_pairs     = vec_len_plus1[4:1];
    wire       odd_lane_en   = ({1'b0, pair_idx, 1'b1} < {1'b0, vec_len});

    wire [31:0] cur_wgt_lo = wgt_even[pair_idx];
    wire [31:0] cur_wgt_hi = odd_lane_en ? wgt_odd[pair_idx] : 32'd0;
    wire [31:0] cur_act_lo = act_even[pair_idx];
    wire [31:0] cur_act_hi = odd_lane_en ? act_odd[pair_idx] : 32'd0;

    wire signed [7:0] w0 = cur_wgt_lo[7:0];
    wire signed [7:0] w1 = cur_wgt_lo[15:8];
    wire signed [7:0] w2 = cur_wgt_lo[23:16];
    wire signed [7:0] w3 = cur_wgt_lo[31:24];
    wire signed [7:0] w4 = cur_wgt_hi[7:0];
    wire signed [7:0] w5 = cur_wgt_hi[15:8];
    wire signed [7:0] w6 = cur_wgt_hi[23:16];
    wire signed [7:0] w7 = cur_wgt_hi[31:24];

    wire signed [7:0] x0 = cur_act_lo[7:0];
    wire signed [7:0] x1 = cur_act_lo[15:8];
    wire signed [7:0] x2 = cur_act_lo[23:16];
    wire signed [7:0] x3 = cur_act_lo[31:24];
    wire signed [7:0] x4 = cur_act_hi[7:0];
    wire signed [7:0] x5 = cur_act_hi[15:8];
    wire signed [7:0] x6 = cur_act_hi[23:16];
    wire signed [7:0] x7 = cur_act_hi[31:24];

    // Stage 1: 8x parallel signed 8x8 multipliers
    wire signed [15:0] p0 = w0 * x0;
    wire signed [15:0] p1 = w1 * x1;
    wire signed [15:0] p2 = w2 * x2;
    wire signed [15:0] p3 = w3 * x3;
    wire signed [15:0] p4 = w4 * x4;
    wire signed [15:0] p5 = w5 * x5;
    wire signed [15:0] p6 = w6 * x6;
    wire signed [15:0] p7 = w7 * x7;

    // Stage 2: Balanced 8-input binary adder tree from registered prod_reg[0..7]
    wire signed [19:0] sum_01     = {{4{prod_reg[0][15]}}, prod_reg[0]} + {{4{prod_reg[1][15]}}, prod_reg[1]};
    wire signed [19:0] sum_23     = {{4{prod_reg[2][15]}}, prod_reg[2]} + {{4{prod_reg[3][15]}}, prod_reg[3]};
    wire signed [19:0] sum_45     = {{4{prod_reg[4][15]}}, prod_reg[4]} + {{4{prod_reg[5][15]}}, prod_reg[5]};
    wire signed [19:0] sum_67     = {{4{prod_reg[6][15]}}, prod_reg[6]} + {{4{prod_reg[7][15]}}, prod_reg[7]};
    wire signed [19:0] sum_03     = sum_01 + sum_23;
    wire signed [19:0] sum_47     = sum_45 + sum_67;
    wire signed [19:0] lane_sum_8 = sum_03 + sum_47;

    wire signed [31:0] biased_acc  = acc_reg + bias_reg;
    wire signed [31:0] shifted_val = biased_acc >>> shift_reg;
    wire signed [31:0] relu_val    = (shifted_val < 32'sd0) ? 32'sd0 : shifted_val;

    integer i;
    always @(posedge clk) begin
        if (!rst_n) begin
            state      <= S_IDLE;
            irq_en     <= 1'b0;
            done_flag  <= 1'b0;
            vec_len    <= 5'd1;
            bias_reg   <= 32'sd0;
            shift_reg  <= 5'd0;
            pair_idx   <= 3'd0;
            pipe_valid <= 1'b0;
            acc_reg    <= 32'sd0;
            out_reg    <= 32'sd0;
            for (i = 0; i < 8; i = i + 1) begin
                wgt_even[i] <= 32'd0;
                wgt_odd[i]  <= 32'd0;
                act_even[i] <= 32'd0;
                act_odd[i]  <= 32'd0;
                prod_reg[i] <= 16'sd0;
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
                    if (!bank_odd)
                        wgt_even[bank_idx] <= wb_dat_i;
                    else
                        wgt_odd[bank_idx]  <= wb_dat_i;
                end else if (addr8 >= 8'hC0) begin
                    if (!bank_odd)
                        act_even[bank_idx] <= wb_dat_i;
                    else
                        act_odd[bank_idx]  <= wb_dat_i;
                end
            end

            if (pipe_valid) begin
                acc_reg <= acc_reg + {{12{lane_sum_8[19]}}, lane_sum_8};
            end

            case (state)
                S_IDLE: begin
                    pipe_valid <= 1'b0;
                    if (wb_write && (addr8 == 8'h00) && wb_dat_i[0]) begin
                        done_flag <= 1'b0;
                        pair_idx  <= 3'd0;
                        acc_reg   <= 32'sd0;
                        state     <= S_COMPUTE;
                    end
                end

                S_COMPUTE: begin
                    prod_reg[0] <= p0;
                    prod_reg[1] <= p1;
                    prod_reg[2] <= p2;
                    prod_reg[3] <= p3;
                    prod_reg[4] <= p4;
                    prod_reg[5] <= p5;
                    prod_reg[6] <= p6;
                    prod_reg[7] <= p7;
                    pipe_valid  <= 1'b1;

                    if ({1'b0, pair_idx} + 4'd1 >= num_pairs) begin
                        state <= S_DRAIN;
                    end else begin
                        pair_idx <= pair_idx + 3'd1;
                    end
                end

                S_DRAIN: begin
                    pipe_valid <= 1'b0;
                    state      <= S_POST;
                end

                S_POST: begin
                    out_reg   <= relu_val;
                    done_flag <= 1'b1;
                    state     <= S_DONE;
                end

                S_DONE: begin
                    pipe_valid <= 1'b0;
                    if (wb_write && (addr8 == 8'h00) && wb_dat_i[0]) begin
                        done_flag <= 1'b0;
                        pair_idx  <= 3'd0;
                        acc_reg   <= 32'sd0;
                        state     <= S_COMPUTE;
                    end else if (!done_flag) begin
                        state <= S_IDLE;
                    end
                end

                default: begin
                    pipe_valid <= 1'b0;
                    state      <= S_IDLE;
                end
            endcase
        end
    end

    always @(*) begin
        case (addr8)
            8'h00:   wb_dat_o = {29'd0, done_flag, irq_en, (state == S_COMPUTE || state == S_DRAIN || state == S_POST)};
            8'h04:   wb_dat_o = {27'd0, vec_len};
            8'h08:   wb_dat_o = bias_reg;
            8'h0C:   wb_dat_o = {27'd0, shift_reg};
            8'h10:   wb_dat_o = out_reg;
            8'h14:   wb_dat_o = 32'h0002_0802;
            default: wb_dat_o = 32'h0000_0000;
        endcase
    end

endmodule
