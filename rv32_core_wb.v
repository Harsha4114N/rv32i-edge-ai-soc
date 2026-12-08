module rv32_core_wb (
    input  wire        clk, rst_n, ext_irq, timer_irq, ai_irq,
    output reg  [31:0] pc,
    output wire [31:0] wb_data,
    output wire        halted, wb_cyc_o, wb_stb_o, wb_we_o,
    output wire [3:0]  wb_sel_o,
    output wire [31:0] wb_adr_o, wb_dat_o,
    input  wire [31:0] wb_dat_i,
    input  wire        wb_ack_i
`ifdef RISCV_FORMAL
    , input wire [31:0] formal_imem_rdata
    , `RVFI_OUTPUTS
`endif
);
    reg mstatus_mie, mstatus_mpie, mie_aie, mie_meie, mie_mtie;
    reg [31:0] mtvec, mepc, mcause;
    wire irq_pending = mstatus_mie &&
        ((mie_aie && ai_irq) || (mie_meie && ext_irq) || (mie_mtie && timer_irq));

    reg id_ex_valid, halted_latched, trap_pending_reg;
    wire ex_pc_redirect, ex_sync_trap, ex_halted, ex_is_csr, ex_is_mret;
    wire load_use_stall, wb_wait_stall, take_trap;
    wire [31:0] ex_redirect_target, if_instr;

    assign halted = ex_halted || halted_latched;
    always @(posedge clk)
        if (!rst_n) halted_latched <= 1'b0;
        else if (ex_halted && !wb_wait_stall) halted_latched <= 1'b1;

    always @(posedge clk)
        if (!rst_n) pc <= 32'd0;
        else if (!halted && !load_use_stall && !wb_wait_stall)
            pc <= (take_trap || ex_sync_trap) ? {mtvec[31:2], 2'b00} :
                  ex_is_mret ? mepc : ex_pc_redirect ? ex_redirect_target : (pc + 32'd4);

`ifdef RISCV_FORMAL
    assign if_instr = formal_imem_rdata;
`else
    rv32_imem u_imem (.word_addr(pc[8:2]), .instr(if_instr));
`endif

    reg [31:0] if_id_instr, if_id_pc;
    reg if_id_valid, if_id_intr;
    always @(posedge clk)
        if (!rst_n) begin
            if_id_instr <= 32'h13; if_id_pc <= 0;
            if_id_valid <= 0; if_id_intr <= 0; trap_pending_reg <= 0;
        end else if (!halted && !load_use_stall && !wb_wait_stall) begin
            if (take_trap || ex_sync_trap || ex_is_mret || ex_pc_redirect) begin
                if_id_instr <= 32'h13; if_id_pc <= 0;
                if_id_valid <= 0; if_id_intr <= 0;
                if (take_trap || ex_sync_trap) trap_pending_reg <= 1;
            end else begin
                if_id_instr <= if_instr; if_id_pc <= pc;
                if_id_valid <= 1; if_id_intr <= trap_pending_reg;
                trap_pending_reg <= 0;
            end
        end

    wire id_rwe, id_mwe, id_asel, id_bsel, id_br, id_jal, id_jalr;
    wire id_csr, id_mret, id_hlt, id_u1, id_u2, id_ill;
    wire [1:0] id_wbs; wire [2:0] id_ims; wire [2:0] id_f3 = if_id_instr[14:12];
    wire [3:0] id_aop;
    wire [4:0] id_rs1 = if_id_instr[19:15], id_rs2 = if_id_instr[24:20], id_wa = if_id_instr[11:7];
    wire [11:0] id_ca = if_id_instr[31:20];
    wire [31:0] id_imm, rf1, rf2;
    rv32_control u_ctrl (.instr(if_id_instr), .reg_write_en(id_rwe), .mem_write_en(id_mwe),
        .alu_a_sel(id_asel), .alu_b_sel(id_bsel), .wb_sel(id_wbs), .imm_sel(id_ims),
        .alu_op(id_aop), .is_branch(id_br), .is_jal(id_jal), .is_jalr(id_jalr),
        .is_csr(id_csr), .is_mret(id_mret), .halted(id_hlt),
        .uses_rs1(id_u1), .uses_rs2(id_u2), .illegal_insn(id_ill));
    rv32_imm_gen u_ig (.instr(if_id_instr), .imm_sel(id_ims), .imm_out(id_imm));

    reg wb_rwe; reg [4:0] wb_wa; reg [31:0] wb_d;
    rv32_regfile u_rf (.clk(clk), .rst_n(rst_n), .write_en(wb_rwe), .write_addr(wb_wa),
        .write_data(wb_d), .read_addr_1(id_rs1), .read_addr_2(id_rs2),
        .read_data_1(rf1), .read_data_2(rf2));
    wire [31:0] rs1_b = (wb_rwe && wb_wa != 0 && wb_wa == id_rs1) ? wb_d : rf1;
    wire [31:0] rs2_b = (wb_rwe && wb_wa != 0 && wb_wa == id_rs2) ? wb_d : rf2;
    reg [31:0] csr_raw;
    always @(*) case (id_ca)
        12'h300: csr_raw = {24'd0, mstatus_mpie, 3'd0, mstatus_mie, 3'd0};
        12'h304: csr_raw = {15'd0, mie_aie, 4'd0, mie_meie, 3'd0, mie_mtie, 7'd0};
        12'h305: csr_raw = mtvec; 12'h341: csr_raw = mepc; 12'h342: csr_raw = mcause;
        12'h344: csr_raw = {15'd0, ai_irq, 4'd0, ext_irq, 3'd0, timer_irq, 7'd0};
        default: csr_raw = 32'd0;
    endcase

    reg [31:0] ex_pc, ex_ins, ex_r1d, ex_r2d, ex_imm, ex_csrd;
    reg [4:0] ex_r1, ex_r2, ex_wa; reg [2:0] ex_f3; reg [11:0] ex_ca;
    reg ex_rwe, ex_mwe, ex_asel, ex_bsel, ex_br, ex_jal, ex_jalr;
    reg ex_csr, ex_mret, ex_hlt, ex_u1, ex_u2, ex_ill, ex_intr;
    reg [1:0] ex_wbs; reg [3:0] ex_aop;
    wire [31:0] csr_wv; wire [31:0] csr_b = (ex_is_csr && ex_ca == id_ca) ? csr_wv : csr_raw;
    assign load_use_stall = if_id_valid && !id_hlt && !halted && !trp_any && id_ex_valid &&
        (ex_wbs == 2'b01) && (ex_wa != 0) &&
        ((id_u1 && ex_wa == id_rs1) || (id_u2 && ex_wa == id_rs2));

    always @(posedge clk)
        if (!rst_n || (!halted && !wb_wait_stall &&
            (take_trap || ex_sync_trap || ex_is_mret || ex_pc_redirect || load_use_stall || !if_id_valid))) begin
            id_ex_valid <= 0; ex_rwe <= 0; ex_mwe <= 0; ex_wbs <= 0;
            ex_br <= 0; ex_jal <= 0; ex_jalr <= 0; ex_csr <= 0;
            ex_mret <= 0; ex_hlt <= 0; ex_ill <= 0; ex_intr <= 0;
        end else if (!halted && !wb_wait_stall) begin
            id_ex_valid <= 1; ex_pc <= if_id_pc; ex_ins <= if_id_instr;
            ex_r1d <= rs1_b; ex_r2d <= rs2_b; ex_imm <= id_imm; ex_csrd <= csr_b;
            ex_r1 <= id_rs1; ex_r2 <= id_rs2; ex_wa <= id_wa; ex_f3 <= id_f3;
            ex_ca <= id_ca; ex_rwe <= id_rwe; ex_mwe <= id_mwe;
            ex_asel <= id_asel; ex_bsel <= id_bsel; ex_wbs <= id_wbs;
            ex_aop <= id_aop; ex_br <= id_br; ex_jal <= id_jal; ex_jalr <= id_jalr;
            ex_csr <= id_csr; ex_mret <= id_mret; ex_hlt <= id_hlt;
            ex_u1 <= id_u1; ex_u2 <= id_u2; ex_ill <= id_ill; ex_intr <= if_id_intr;
        end else if (id_ex_valid) begin
            if (faw) ex_r1d <= wb_d;
            if (fbw) ex_r2d <= wb_d;
        end

    reg m_rwe, m_mwe, m_ld;
    reg [4:0] m_wa; reg [2:0] m_f3; reg [3:0] m_bm;
    reg [31:0] m_alud, m_wd, m_nld;
    wire fam = m_rwe && !m_ld && (m_wa != 0) && (m_wa == ex_r1);
    wire faw = wb_rwe && (wb_wa != 0) && (wb_wa == ex_r1);
    wire fbm = m_rwe && !m_ld && (m_wa != 0) && (m_wa == ex_r2);
    wire fbw = wb_rwe && (wb_wa != 0) && (wb_wa == ex_r2);
    wire [31:0] oa = fam ? m_nld : (faw ? wb_d : ex_r1d);
    wire [31:0] ob = fbm ? m_nld : (fbw ? wb_d : ex_r2d);
    wire [31:0] alur;
    rv32_alu u_alu (.a(ex_asel ? ex_pc : oa), .b(ex_bsel ? ex_imm : ob),
        .alu_op(ex_aop), .result(alur), .zero());

    reg br_t;
    always @(*) case (ex_f3)
        3'd0: br_t = (oa == ob); 3'd1: br_t = (oa != ob);
        3'd4: br_t = ($signed(oa) <  $signed(ob));
        3'd5: br_t = ($signed(oa) >= $signed(ob));
        3'd6: br_t = (oa <  ob); 3'd7: br_t = (oa >= ob);
        default: br_t = 0;
    endcase
    wire raw_tk = (ex_br && br_t) || ex_jal || ex_jalr;
    wire raw_ld = (ex_wbs == 2'b01), raw_st = ex_mwe;
    assign ex_redirect_target = ex_jalr ? ((oa + ex_imm) & 32'hFFFF_FFFE) : (ex_pc + ex_imm);
    wire mmis = (raw_ld || raw_st) &&
        (((ex_f3[1:0] == 2'd1) && alur[0]) || ((ex_f3[1:0] == 2'd2) && (alur[1:0] != 0)));
    wire pmis = raw_tk && (ex_redirect_target[1:0] != 0);
    assign take_trap = irq_pending && id_ex_valid && !wb_wait_stall && !ex_hlt && !ex_csr && !ex_mret && !ex_ill;
    assign ex_sync_trap = id_ex_valid && !take_trap && (ex_ill || (ex_ins == 32'h73) || mmis || pmis);

    wire trp_any = take_trap || ex_sync_trap;
    assign wb_data = wb_d;
    assign ex_halted = id_ex_valid && ex_hlt && !trp_any;
    assign ex_is_csr = id_ex_valid && ex_csr && !trp_any;
    assign ex_is_mret = id_ex_valid && ex_mret && !trp_any;
    assign ex_pc_redirect = id_ex_valid && raw_tk && !trp_any;
    wire e_rwe = id_ex_valid && ex_rwe && !trp_any;
    wire e_mwe = id_ex_valid && ex_mwe && !trp_any;
    wire e_ld  = id_ex_valid && raw_ld && !trp_any;
    wire [3:0] e_bm = (ex_f3[1:0] == 2'd0) ? (4'b0001 << alur[1:0]) :
                      (ex_f3[1:0] == 2'd1) ? (4'b0011 << alur[1:0]) : 4'b1111;
    wire [31:0] csrop = ex_f3[2] ? {27'd0, ex_r1} : oa;
    assign csr_wv = (ex_f3[1:0] == 2'd1) ? csrop :
                    (ex_f3[1:0] == 2'd2) ? (ex_csrd | csrop) : (ex_csrd & ~csrop);

    always @(posedge clk)
        if (!rst_n) begin
            mstatus_mie <= 0; mstatus_mpie <= 0; mie_aie <= 0; mie_meie <= 0; mie_mtie <= 0;
            mtvec <= 0; mepc <= 0; mcause <= 0;
        end else if (!wb_wait_stall) begin
            if (trp_any) begin
                mepc <= ex_pc;
                mcause <= take_trap ? ((mie_aie && ai_irq) ? 32'h8000_0010 :
                          (mie_meie && ext_irq) ? 32'h8000_000B : 32'h8000_0007) :
                          (ex_ins == 32'h73 ? 32'd11 : pmis ? 32'd0 :
                           raw_ld ? 32'd4 : raw_st ? 32'd6 : 32'd2);
                mstatus_mpie <= mstatus_mie; mstatus_mie <= 0;
            end else if (ex_is_mret) begin
                mstatus_mie <= mstatus_mpie; mstatus_mpie <= 1;
            end else if (ex_is_csr) case (ex_ca)
                12'h300: begin mstatus_mie <= csr_wv[3]; mstatus_mpie <= csr_wv[7]; end
                12'h304: begin mie_aie <= csr_wv[16]; mie_meie <= csr_wv[11]; mie_mtie <= csr_wv[7]; end
                12'h305: mtvec <= {csr_wv[31:2], 2'b00};
                12'h341: mepc  <= {csr_wv[31:2], 2'b00};
                12'h342: mcause <= csr_wv;
            endcase
        end

    wire [31:0] pc4 = ex_pc + 32'd4;
    wire [31:0] nld = (ex_wbs == 2'd2) ? pc4 : (ex_wbs == 2'd3) ? ex_csrd : alur;
    wire [31:0] sts = ob << (8 * alur[1:0]);
    always @(posedge clk)
        if (!rst_n) begin
            m_rwe <= 0; m_mwe <= 0; m_ld <= 0; m_wa <= 0; m_f3 <= 0;
            m_bm <= 0; m_alud <= 0; m_wd <= 0; m_nld <= 0;
        end else if (!wb_wait_stall) begin
            if (id_ex_valid && !halted_latched) begin
                m_rwe <= e_rwe; m_mwe <= e_mwe; m_ld <= e_ld; m_wa <= ex_wa;
                m_f3 <= ex_f3; m_bm <= e_bm; m_alud <= alur; m_wd <= sts; m_nld <= nld;
            end else begin
                m_rwe <= 0; m_mwe <= 0; m_ld <= 0;
            end
        end
    assign wb_cyc_o = m_ld || m_mwe; assign wb_stb_o = wb_cyc_o;
    assign wb_we_o = m_mwe; assign wb_sel_o = m_bm;
    assign wb_adr_o = {m_alud[31:2], 2'b00}; assign wb_dat_o = m_wd;
    assign wb_wait_stall = wb_cyc_o && !wb_ack_i;

    wire [31:0] lds = wb_dat_i >> (8 * m_alud[1:0]);
    reg [31:0] lda;
    always @(*) case (m_f3)
        3'd0: lda = {{24{lds[7]}},  lds[7:0]};
        3'd1: lda = {{16{lds[15]}}, lds[15:0]};
        3'd4: lda = {24'd0, lds[7:0]};
        3'd5: lda = {16'd0, lds[15:0]};
        default: lda = wb_dat_i;
    endcase
    wire [31:0] wbm = m_ld ? lda : m_nld;
    always @(posedge clk)
        if (!rst_n) begin wb_rwe <= 0; wb_wa <= 0; wb_d <= 0; end
        else if (wb_wait_stall || !m_rwe) wb_rwe <= 0;
        else begin wb_rwe <= 1; wb_wa <= m_wa; wb_d <= wbm; end

`ifdef RISCV_FORMAL
    wire [31:0] xpcw = trp_any ? {mtvec[31:2], 2'b00} :
                       ex_is_mret ? mepc : ex_pc_redirect ? ex_redirect_target : (ex_pc + 32'd4);
    reg mv, mt, mh, mi;
    reg [31:0] mins, mpcr, mpcw, mr1d, mr2d, mmadr, mmwd;
    reg [4:0] mr1a, mr2a, mrda; reg [3:0] mrm, mwm;
    always @(posedge clk)
        if (!rst_n) begin
            mv <= 0; mt <= 0; mh <= 0; mi <= 0; mins <= 0; mpcr <= 0; mpcw <= 0;
            mr1a <= 0; mr2a <= 0; mr1d <= 0; mr2d <= 0; mrda <= 0;
            mmadr <= 0; mrm <= 0; mwm <= 0; mmwd <= 0;
        end else if (!wb_wait_stall) begin
            mv <= id_ex_valid && !halted_latched;
            mt <= trp_any; mh <= ex_halted; mi <= ex_intr;
            mins <= ex_ins; mpcr <= ex_pc; mpcw <= xpcw;
            mr1a <= ex_u1 ? ex_r1 : 0; mr2a <= ex_u2 ? ex_r2 : 0;
            mr1d <= (ex_u1 && ex_r1 != 0) ? oa : 0;
            mr2d <= (ex_u2 && ex_r2 != 0) ? ob : 0;
            mrda <= e_rwe ? ex_wa : 0;
            mmadr <= (e_ld || e_mwe) ? {alur[31:2], 2'b00} : 0;
            mrm <= e_ld ? e_bm : 0; mwm <= e_mwe ? e_bm : 0;
            mmwd <= e_mwe ? sts : 0;
        end

    reg wv, wt, wh, wi; reg [63:0] wo;
    reg [31:0] wins, wpcr, wpcw, wr1d, wr2d, wrdd, wmadr, wmrd, wmwd;
    reg [4:0] wr1a, wr2a, wrda; reg [3:0] wrm, wwm;
    always @(posedge clk)
        if (!rst_n) begin
            wv <= 0; wo <= 0; wt <= 0; wh <= 0; wi <= 0;
            wins <= 0; wpcr <= 0; wpcw <= 0; wr1a <= 0; wr2a <= 0;
            wr1d <= 0; wr2d <= 0; wrda <= 0; wrdd <= 0;
            wmadr <= 0; wrm <= 0; wwm <= 0; wmrd <= 0; wmwd <= 0;
        end else if (wb_wait_stall || !mv) begin if (wv) wo <= wo + 64'd1; wv <= 0; end
        else begin
            wv <= 1; if (wv) wo <= wo + 64'd1; wt <= mt; wh <= mh; wi <= mi;
            wins <= mins; wpcr <= mpcr; wpcw <= mpcw;
            wr1a <= mr1a; wr2a <= mr2a; wr1d <= mr1d; wr2d <= mr2d;
            wrda <= mrda; wrdd <= (mrda != 0) ? wbm : 0;
            wmadr <= mmadr; wrm <= mrm; wwm <= mwm;
            wmrd <= (mrm != 0) ? wb_dat_i : 0; wmwd <= mmwd;
        end
    assign rvfi_valid = wv; assign rvfi_order = wo; assign rvfi_insn = wins;
    assign rvfi_trap = wt; assign rvfi_halt = wh; assign rvfi_intr = wi;
    assign rvfi_mode = 2'b11; assign rvfi_ixl = 2'b01;
    assign rvfi_rs1_addr = wr1a; assign rvfi_rs2_addr = wr2a;
    assign rvfi_rs1_rdata = wr1d; assign rvfi_rs2_rdata = wr2d;
    assign rvfi_rd_addr = wrda; assign rvfi_rd_wdata = wrdd;
    assign rvfi_pc_rdata = wpcr; assign rvfi_pc_wdata = wpcw;
    assign rvfi_mem_addr = wmadr; assign rvfi_mem_rmask = wrm; assign rvfi_mem_wmask = wwm;
    assign rvfi_mem_rdata = wmrd; assign rvfi_mem_wdata = wmwd;
`endif
endmodule
