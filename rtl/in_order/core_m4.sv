// M4 in-order RV64IMA reference core: the M3 pipeline plus CSR-immediate
// decoding and a Linux-fixmap global TLB flush. 2-wide fetch into an 8-entry
// FIB; 1-wide decode/execute/commit. M3 behavior remains in core_m3; this is
// still a reference core, not the final out-of-order implementation.
module core_m4 (
  input logic clk_i,
  input logic rst_ni,

  output logic i_req_valid_o,
  output logic [63:0] i_req_addr_o,
  input logic i_resp_valid_i,
  input logic [63:0] i_resp_rdata_i,
  input logic i_resp_error_i,

  output logic d_req_valid_o,
  output logic d_req_write_o,
  output logic [63:0] d_req_addr_o,
  output logic [63:0] d_req_wdata_o,
  output logic [7:0] d_req_wstrb_o,
  input logic d_resp_valid_i,
  input logic [63:0] d_resp_rdata_i,
  input logic d_resp_error_i,
  output logic d_req_atomic_o,
  output logic [1:0] d_atomic_size_o,
  output logic [4:0] d_atomic_op_o,
  input logic [63:0] d_atomic_rdata_i,

  output logic [63:0] ptw_i_addr0_o,
  output logic [63:0] ptw_i_addr1_o,
  output logic [63:0] ptw_i_addr2_o,
  input logic [63:0] ptw_i_rdata0_i,
  input logic [63:0] ptw_i_rdata1_i,
  input logic [63:0] ptw_i_rdata2_i,
  output logic ptw_i_we_o,
  output logic [63:0] ptw_i_waddr_o,
  output logic [63:0] ptw_i_wdata_o,
  output logic [63:0] ptw_d_addr0_o,
  output logic [63:0] ptw_d_addr1_o,
  output logic [63:0] ptw_d_addr2_o,
  input logic [63:0] ptw_d_rdata0_i,
  input logic [63:0] ptw_d_rdata1_i,
  input logic [63:0] ptw_d_rdata2_i,
  output logic ptw_d_we_o,
  output logic [63:0] ptw_d_waddr_o,
  output logic [63:0] ptw_d_wdata_o,

  input logic mtip_i,
  input logic msip_i,
  input logic meip_i,
  input logic seip_i,
  input logic [63:0] mtime_i,

  output logic trace_valid_o,
  output logic [63:0] trace_pc_o,
  output logic [31:0] trace_instr_o,
  output logic [4:0] trace_rd_o,
  output logic [63:0] trace_wdata_o,
  output logic trace_mem_we_o,
  output logic trace_mem_re_o,
  output logic [63:0] trace_mem_addr_o,
  output logic [63:0] trace_mem_wdata_o,
  output logic [63:0] trace_mem_rdata_o,
  output logic trace_exception_o,
  output logic [1:0] trace_priv_o
);

  import core_pkg::*;

  // ---------------------------------------------------------------
  // Fetch / FIB
  // ---------------------------------------------------------------
  logic fib_valid;
  logic [31:0] fib_instr;
  logic [63:0] fib_pc;
  logic [63:0] fetch_pc;
  logic [63:0] fetch_block_vaddr;
  logic [63:0] fetch_pa;
  logic mmu_i_fault;
  logic [3:0] mmu_i_cause;
  /* verilator lint_off UNUSEDSIGNAL */
  logic [63:0] mmu_i_tval;
  /* verilator lint_on UNUSEDSIGNAL */
  logic fetch_mem_fault;
  logic [63:0] fetch_mem_fault_pc;
  logic fetch_fault;
  logic [63:0] fetch_fault_pc;
  logic [3:0] fetch_fault_cause;
  logic fib_pop;
  logic fetch_flush;
  logic [63:0] fetch_flush_pc;

  fetch_unit_m3 u_fetch (
    .clk_i(clk_i),
    .rst_ni(rst_ni),
    .flush_i(fetch_flush),
    .flush_pc_i(fetch_flush_pc),
    .fetch_phys_addr_i(fetch_pa),
    .fetch_fault_i(mmu_i_fault || fetch_mem_fault),
    .i_req_valid_o(i_req_valid_o),
    .i_req_addr_o(i_req_addr_o),
    .i_resp_valid_i(i_resp_valid_i),
    .i_resp_rdata_i(i_resp_rdata_i),
    .i_resp_error_i(i_resp_error_i),
    .fib_valid_o(fib_valid),
    .fib_instr_o(fib_instr),
    .fib_pc_o(fib_pc),
    .fib_pop_i(fib_pop),
    .fetch_pc_o(fetch_pc),
    .fetch_block_vaddr_o(fetch_block_vaddr),
    .fetch_fault_o(fetch_mem_fault),
    .fetch_fault_pc_o(fetch_mem_fault_pc)
  );

  assign fetch_fault = mmu_i_fault || fetch_mem_fault;
  assign fetch_fault_pc = mmu_i_fault ? fetch_pc : fetch_mem_fault_pc;
  assign fetch_fault_cause = mmu_i_fault ? mmu_i_cause : 4'd1;

  // ---------------------------------------------------------------
  // Decode and register-file read
  // ---------------------------------------------------------------
  decoded_t dec;
  decoder #(.CSR_IMMEDIATE(1'b1)) u_decoder (
    .instr_i(fib_instr),
    .dec_o(dec)
  );

  logic [63:0] id_rs1_reg;
  logic [63:0] id_rs2_reg;
  logic [63:0] id_rs1_val;
  logic [63:0] id_rs2_val;

  // ---------------------------------------------------------------
  // Pipeline registers
  // ---------------------------------------------------------------
  logic id_ex_valid_q;
  // The accepted M2 core does not use the M3 A-extension/sfence fields.
  /* verilator lint_off UNUSEDSIGNAL */
  decoded_t id_ex_dec_q;
  /* verilator lint_on UNUSEDSIGNAL */
  logic [63:0] id_ex_pc_q;
  logic [31:0] id_ex_instr_q;
  logic [63:0] id_ex_rs1_q;
  logic [63:0] id_ex_rs2_q;
  logic [1:0] id_ex_priv_q;

  logic ex_mem_valid_q;
  mem_ctrl_t ex_mem_dec_q;
  logic ex_mem_csr_q;
  logic ex_mem_amo_q;
  logic [4:0] ex_mem_amo_op_q;
  logic ex_mem_lr_q;
  logic ex_mem_sc_q;
  logic ex_mem_sc_ok_q;
  logic [63:0] ex_mem_pc_q;
  logic [31:0] ex_mem_instr_q;
  logic [63:0] ex_mem_result_q;
  logic [63:0] ex_mem_mem_addr_q;
  logic [63:0] ex_mem_store_data_q;
  logic [1:0] ex_mem_priv_q;

  logic mem_wb_valid_q;
  logic mem_wb_reg_write_q;
  logic [4:0] mem_wb_rd_q;
  logic mem_wb_fence_i_q;
  logic [63:0] mem_wb_pc_q;
  logic [31:0] mem_wb_instr_q;
  logic [63:0] mem_wb_wdata_q;
  logic mem_wb_mem_we_q;
  logic mem_wb_mem_re_q;
  logic [1:0] mem_wb_mem_size_q;
  logic [63:0] mem_wb_mem_addr_q;
  logic [63:0] mem_wb_mem_wdata_q;
  logic [63:0] mem_wb_mem_rdata_q;
  logic [1:0] mem_wb_priv_q;

  logic flush_wb;
  logic res_valid_q;
  logic [63:0] res_addr_q;
  logic fetch_fault_q;
  logic [63:0] fetch_fault_pc_q;
  logic [3:0] fetch_fault_cause_q;

  // ---------------------------------------------------------------
  // Register file with WB-to-ID bypass
  // ---------------------------------------------------------------
  logic [63:0] wb_wdata;
  logic wb_we;
  logic [4:0] wb_rd;

  assign wb_we = mem_wb_valid_q && mem_wb_reg_write_q;
  assign wb_rd = mem_wb_rd_q;
  assign wb_wdata = mem_wb_wdata_q;

  regfile u_regfile (
    .clk_i(clk_i),
    .rst_ni(rst_ni),
    .rs1_i(dec.rs1),
    .rs2_i(dec.rs2),
    .rs1_o(id_rs1_reg),
    .rs2_o(id_rs2_reg),
    .we_i(wb_we),
    .rd_i(wb_rd),
    .wdata_i(wb_wdata)
  );

  always_comb begin
    id_rs1_val = id_rs1_reg;
    id_rs2_val = id_rs2_reg;
    if (wb_we && (wb_rd != 5'd0)) begin
      if (wb_rd == dec.rs1) id_rs1_val = wb_wdata;
      if (wb_rd == dec.rs2) id_rs2_val = wb_wdata;
    end
  end

  // ---------------------------------------------------------------
  // CSR and privilege state
  // ---------------------------------------------------------------
  logic csr_req;
  logic csr_write;
  logic csr_write_en;
  logic [11:0] csr_addr;
  logic [2:0] csr_op;
  logic [63:0] csr_src;
  logic [63:0] csr_rdata;
  logic csr_illegal;
  logic [63:0] trap_vector;
  logic irq_valid;
  logic [3:0] irq_cause;
  logic [1:0] csr_priv;
  logic [63:0] pmpcfg;
  logic [511:0] pmpaddr;
  logic [63:0] csr_satp;
  /* verilator lint_off UNUSEDSIGNAL */
  logic [63:0] csr_menvcfg;
  /* verilator lint_on UNUSEDSIGNAL */
  logic csr_sum;
  logic csr_mxr;

  logic trap_i;
  logic trap_is_interrupt;
  logic [63:0] trap_pc;
  logic [3:0] trap_cause;
  logic [63:0] trap_tval;

  logic mret_pulse;
  logic sret_pulse;

  assign csr_addr = id_ex_dec_q.csr_addr;
  assign csr_op = id_ex_dec_q.csr_op;
  assign csr_req = id_ex_valid_q && (id_ex_dec_q.csr_op != 3'd0) && !flush_wb;
  assign csr_write = id_ex_valid_q && id_ex_dec_q.csr_write && !flush_wb;
  assign csr_write_en = csr_write && !irq_take && !trap_mem && !trap_ex;
  assign csr_src = ((id_ex_dec_q.csr_op == 3'd5) ||
                    (id_ex_dec_q.csr_op == 3'd6) ||
                    (id_ex_dec_q.csr_op == 3'd7))
                   ? {59'h0, id_ex_dec_q.imm[4:0]} : ex_rs1;

  csr_m2 u_csr (
    .clk_i(clk_i),
    .rst_ni(rst_ni),
    .csr_req_i(csr_req),
    .csr_write_i(csr_write),
    .csr_write_en_i(csr_write_en),
    .csr_addr_i(csr_addr),
    .csr_op_i(csr_op),
    .csr_src_i(csr_src),
    .csr_rdata_o(csr_rdata),
    .csr_illegal_o(csr_illegal),
    .commit_count_i({1'b0, mem_wb_valid_q}),
    .trap_i(trap_i),
    .trap_is_interrupt_i(trap_is_interrupt),
    .trap_pc_i(trap_pc),
    .trap_cause_i(trap_cause),
    .trap_tval_i(trap_tval),
    .trap_vector_o(trap_vector),
    .mret_i(mret_pulse),
    .sret_i(sret_pulse),
    .mtip_i(mtip_i),
    .msip_i(msip_i),
    .meip_i(meip_i),
    .seip_i(seip_i),
    .mtime_i(mtime_i),
    .irq_valid_o(irq_valid),
    .irq_cause_o(irq_cause),
    .priv_o(csr_priv),
    .pmpcfg_o(pmpcfg),
    .pmpaddr_o(pmpaddr),
    .satp_o(csr_satp),
    .mstatus_sum_o(csr_sum),
    .mstatus_mxr_o(csr_mxr),
    .menvcfg_o(csr_menvcfg)
  );

  // ---------------------------------------------------------------
  // M3 translation and SFENCE/satp handling
  // ---------------------------------------------------------------
  logic mmu_d_fault;
  logic [3:0] mmu_d_cause;
  logic [63:0] mmu_d_tval;
  logic [63:0] mmu_d_pa;
  logic flush_ex;
  logic mmu_sfence;
  logic [63:0] mmu_sfence_va;
  logic [15:0] mmu_sfence_asid;
  logic satp_write_ex;

  assign satp_write_ex = id_ex_valid_q && id_ex_dec_q.csr_write &&
                         (csr_addr == 12'h180);
  assign mmu_sfence = id_ex_valid_q &&
                      ((id_ex_dec_q.sfence_vma && (csr_priv != 2'b00)) ||
                       satp_write_ex);
  assign mmu_sfence_va = ex_rs1;
  assign mmu_sfence_asid = ex_rs2[15:0];
  assign flush_ex = id_ex_valid_q &&
                    ((id_ex_dec_q.sfence_vma && (csr_priv != 2'b00)) ||
                     satp_write_ex) &&
                    !sfence_illegal && !csr_illegal;

  mmu #(.FLUSH_GLOBAL_ON_SFENCE(1'b1)) u_mmu_i (
    .clk_i(clk_i), .rst_ni(rst_ni),
    .satp_i(csr_satp), .priv_i(csr_priv),
    .mstatus_sum_i(csr_sum), .mstatus_mxr_i(csr_mxr),
    .va_i(fetch_block_vaddr), .access_i(2'd2),
    .sfence_i(mmu_sfence), .sfence_va_i(mmu_sfence_va),
    .sfence_asid_i(mmu_sfence_asid), .satp_write_i(satp_write_ex),
    .pmpcfg_i(pmpcfg), .pmpaddr_i(pmpaddr),
    .pa_o(fetch_pa), .fault_o(mmu_i_fault), .cause_o(mmu_i_cause),
    .tval_o(mmu_i_tval),
    .ptw_addr0_o(ptw_i_addr0_o), .ptw_addr1_o(ptw_i_addr1_o),
    .ptw_addr2_o(ptw_i_addr2_o),
    .ptw_rdata0_i(ptw_i_rdata0_i), .ptw_rdata1_i(ptw_i_rdata1_i),
    .ptw_rdata2_i(ptw_i_rdata2_i),
    .ptw_we_o(ptw_i_we_o), .ptw_waddr_o(ptw_i_waddr_o),
    .ptw_wdata_o(ptw_i_wdata_o)
  );

  mmu #(.FLUSH_GLOBAL_ON_SFENCE(1'b1)) u_mmu_d (
    .clk_i(clk_i), .rst_ni(rst_ni),
    .satp_i(csr_satp), .priv_i(csr_priv),
    .mstatus_sum_i(csr_sum), .mstatus_mxr_i(csr_mxr),
    .va_i(ex_result),
    .access_i(id_ex_dec_q.mem_write ? 2'd1 : 2'd0),
    .sfence_i(mmu_sfence), .sfence_va_i(mmu_sfence_va),
    .sfence_asid_i(mmu_sfence_asid), .satp_write_i(satp_write_ex),
    .pmpcfg_i(pmpcfg), .pmpaddr_i(pmpaddr),
    .pa_o(mmu_d_pa), .fault_o(mmu_d_fault), .cause_o(mmu_d_cause),
    .tval_o(mmu_d_tval),
    .ptw_addr0_o(ptw_d_addr0_o), .ptw_addr1_o(ptw_d_addr1_o),
    .ptw_addr2_o(ptw_d_addr2_o),
    .ptw_rdata0_i(ptw_d_rdata0_i), .ptw_rdata1_i(ptw_d_rdata1_i),
    .ptw_rdata2_i(ptw_d_rdata2_i),
    .ptw_we_o(ptw_d_we_o), .ptw_waddr_o(ptw_d_waddr_o),
    .ptw_wdata_o(ptw_d_wdata_o)
  );

  // ---------------------------------------------------------------
  // PMP checks
  // ---------------------------------------------------------------
  logic pmp_instr_allow;
  logic pmp_data_allow;

  pmp u_pmp_instr (
    .priv_i(csr_priv),
    .pmpcfg_i(pmpcfg),
    .pmpaddr_i(pmpaddr),
    .req_type_i(2'd2),
    .addr_i(id_ex_pc_q),
    .allow_o(pmp_instr_allow)
  );

  pmp u_pmp_data (
    .priv_i(csr_priv),
    .pmpcfg_i(pmpcfg),
    .pmpaddr_i(pmpaddr),
    .req_type_i(id_ex_dec_q.mem_write ? 2'd1 : 2'd0),
    .addr_i(mmu_d_pa),
    .allow_o(pmp_data_allow)
  );

  // ---------------------------------------------------------------
  // EX forwarding, ALU, and MDU
  // ---------------------------------------------------------------
  logic [63:0] ex_rs1;
  logic [63:0] ex_rs2;
  logic [63:0] alu_a;
  logic [63:0] alu_b;
  logic [63:0] alu_result;
  logic alu_zero;
  logic alu_lt;
  logic alu_ltu;
  logic [63:0] mdu_result;

  always_comb begin
    ex_rs1 = id_ex_rs1_q;
    ex_rs2 = id_ex_rs2_q;
    if (id_ex_dec_q.rs1 != 5'd0) begin
      if (ex_mem_valid_q && ex_mem_dec_q.reg_write && !ex_mem_dec_q.mem_read &&
          (ex_mem_dec_q.rd == id_ex_dec_q.rs1)) begin
        ex_rs1 = ex_mem_result_q;
      end else if (mem_wb_valid_q && mem_wb_reg_write_q &&
                   (mem_wb_rd_q == id_ex_dec_q.rs1)) begin
        ex_rs1 = mem_wb_wdata_q;
      end
    end
    if (id_ex_dec_q.rs2 != 5'd0) begin
      if (ex_mem_valid_q && ex_mem_dec_q.reg_write && !ex_mem_dec_q.mem_read &&
          (ex_mem_dec_q.rd == id_ex_dec_q.rs2)) begin
        ex_rs2 = ex_mem_result_q;
      end else if (mem_wb_valid_q && mem_wb_reg_write_q &&
                   (mem_wb_rd_q == id_ex_dec_q.rs2)) begin
        ex_rs2 = mem_wb_wdata_q;
      end
    end
  end

  assign alu_a = id_ex_dec_q.alu_a_pc ? id_ex_pc_q :
                 id_ex_dec_q.alu_a_zero ? 64'h0 : ex_rs1;
  assign alu_b = id_ex_dec_q.alu_b_imm ? id_ex_dec_q.imm : ex_rs2;

  alu u_alu (
    .a_i(alu_a),
    .b_i(alu_b),
    .op_i(id_ex_dec_q.alu_op),
    .word_op_i(id_ex_dec_q.word_op),
    .result_o(alu_result),
    .zero_o(alu_zero),
    .lt_o(alu_lt),
    .ltu_o(alu_ltu)
  );

  mdu u_mdu (
    .a_i(ex_rs1),
    .b_i(ex_rs2),
    .op_i(id_ex_dec_q.mdu_op),
    .result_o(mdu_result)
  );

  logic branch_taken;
  always_comb begin
    branch_taken = 1'b0;
    case (id_ex_dec_q.branch_op)
      BR_EQ:  branch_taken = alu_zero;
      BR_NE:  branch_taken = !alu_zero;
      BR_LT:  branch_taken = alu_lt;
      BR_GE:  branch_taken = !alu_lt;
      BR_LTU: branch_taken = alu_ltu;
      BR_GEU: branch_taken = !alu_ltu;
      default: branch_taken = 1'b0;
    endcase
  end

  logic [63:0] jal_target;
  logic [63:0] jalr_target;
  logic [63:0] branch_target;
  logic [63:0] redirect_pc;
  logic redirect_ex;
  logic redirect_candidate;
  logic target_misaligned;
  logic ret_illegal_local;

  assign jal_target = id_ex_pc_q + id_ex_dec_q.imm;
  assign jalr_target = (ex_rs1 + id_ex_dec_q.imm) & ~64'h1;
  assign branch_target = id_ex_pc_q + id_ex_dec_q.imm;

  assign ret_illegal_local = (id_ex_dec_q.mret && (csr_priv != 2'b11)) ||
                             (id_ex_dec_q.sret && (csr_priv != 2'b01));
  assign redirect_candidate = id_ex_dec_q.jal || id_ex_dec_q.jalr ||
                              (id_ex_dec_q.branch && branch_taken) ||
                              (id_ex_dec_q.mret && !ret_illegal_local) ||
                              (id_ex_dec_q.sret && !ret_illegal_local);

  always_comb begin
    if (flush_ex) redirect_pc = id_ex_pc_q + 64'h4;
    else if (id_ex_dec_q.mret || id_ex_dec_q.sret) redirect_pc = csr_rdata;
    else if (id_ex_dec_q.jal) redirect_pc = jal_target;
    else if (id_ex_dec_q.jalr) redirect_pc = jalr_target;
    else redirect_pc = branch_target;
  end

  assign target_misaligned = redirect_candidate && !flush_ex &&
                             (redirect_pc[1:0] != 2'b00);

  logic [63:0] ex_result;
  logic [63:0] ex_store_data;

  always_comb begin
    if (id_ex_dec_q.mdu_op != MDU_NONE) begin
      ex_result = mdu_result;
    end else if (id_ex_dec_q.jal || id_ex_dec_q.jalr) begin
      ex_result = id_ex_pc_q + 64'h4;
    end else if (id_ex_dec_q.csr_read && (id_ex_dec_q.csr_op != 3'd0)) begin
      ex_result = csr_rdata;
    end else begin
      ex_result = alu_result;
    end
  end

  assign ex_store_data = ex_rs2;

  logic sc_ok;
  logic [63:0] amo_wb_data;
  assign sc_ok = id_ex_dec_q.sc && res_valid_q &&
                 !(ex_mem_valid_q && (ex_mem_dec_q.mem_write || ex_mem_amo_q)) &&
                 (res_addr_q == mmu_d_pa);
  always_comb begin
    amo_wb_data = d_atomic_rdata_i;
    if (ex_mem_dec_q.mem_size == 2'd2) begin
      amo_wb_data = {{32{d_atomic_rdata_i[31]}}, d_atomic_rdata_i[31:0]};
    end
  end

  // ---------------------------------------------------------------
  // Exception and interrupt selection
  // ---------------------------------------------------------------
  logic data_misaligned;
  logic pmp_data_fault;
  logic pmp_instr_fault;
  logic mmu_data_fault;
  logic sfence_illegal;

  always_comb begin
    data_misaligned = 1'b0;
    if (id_ex_dec_q.mem_read || id_ex_dec_q.mem_write) begin
      case (id_ex_dec_q.mem_size)
        2'd1: data_misaligned = ex_result[0];
        2'd2: data_misaligned = |ex_result[1:0];
        2'd3: data_misaligned = |ex_result[2:0];
        default: data_misaligned = 1'b0;
      endcase
    end
  end

  assign pmp_data_fault = (id_ex_dec_q.mem_read || id_ex_dec_q.mem_write) &&
                          !pmp_data_allow;
  assign pmp_instr_fault = !pmp_instr_allow;
  assign mmu_data_fault = (id_ex_dec_q.mem_read || id_ex_dec_q.mem_write) &&
                          mmu_d_fault;
  assign sfence_illegal = id_ex_dec_q.sfence_vma && (csr_priv == 2'b00);

  logic [3:0] trap_ex_cause;
  logic [63:0] trap_ex_tval;
  logic trap_ex_cond;
  logic trap_ex;

  always_comb begin
    trap_ex_cause = 4'd0;
    trap_ex_tval = 64'h0;
    if (pmp_instr_fault) begin
      trap_ex_cause = 4'd1;
      trap_ex_tval = id_ex_pc_q;
    end else if (target_misaligned) begin
      trap_ex_cause = 4'd0;
      trap_ex_tval = redirect_pc;
    end else if (data_misaligned) begin
      trap_ex_cause = id_ex_dec_q.mem_write ? 4'd6 : 4'd4;
      trap_ex_tval = ex_result;
    end else if (mmu_data_fault) begin
      trap_ex_cause = mmu_d_cause;
      trap_ex_tval = mmu_d_tval;
    end else if (pmp_data_fault) begin
      trap_ex_cause = id_ex_dec_q.mem_write ? 4'd7 : 4'd5;
      trap_ex_tval = ex_result;
    end else if (id_ex_dec_q.ecall) begin
      trap_ex_cause = (csr_priv == 2'b11) ? 4'd11 :
                      (csr_priv == 2'b01) ? 4'd9 : 4'd8;
    end else if (id_ex_dec_q.ebreak) begin
      trap_ex_cause = 4'd3;
    end else if (csr_illegal || ret_illegal_local || id_ex_dec_q.illegal ||
                 sfence_illegal) begin
      trap_ex_cause = 4'd2;
      trap_ex_tval = {32'h0, id_ex_instr_q};
    end
  end

  assign trap_ex_cond = pmp_instr_fault || target_misaligned || data_misaligned ||
                        mmu_data_fault || pmp_data_fault || id_ex_dec_q.ecall ||
                        id_ex_dec_q.ebreak || csr_illegal || ret_illegal_local ||
                        id_ex_dec_q.illegal || sfence_illegal;
  assign trap_ex = id_ex_valid_q && trap_ex_cond && !flush_wb && !trap_mem;

  // A load/store error is detected in MEM after the requested access. The
  // behavioral platform has no wait states; an unmapped address returns an
  // error in the same cycle.
  logic mem_busy;
  logic trap_mem;
  logic [3:0] trap_mem_cause;
  logic normal_mem;
  assign mem_busy = ex_mem_valid_q &&
                    (ex_mem_dec_q.mem_read || ex_mem_dec_q.mem_write) &&
                    !flush_wb;
  assign normal_mem = mem_busy && !ex_mem_amo_q &&
                      !(ex_mem_sc_q && !ex_mem_sc_ok_q);
  assign d_req_valid_o = normal_mem;
  assign d_req_write_o = ex_mem_dec_q.mem_write;
  assign d_req_addr_o = ex_mem_mem_addr_q;
  assign d_req_wdata_o = ex_mem_store_data_q;
  assign d_req_wstrb_o = (ex_mem_dec_q.mem_size == 2'd0) ? 8'h01 :
                         (ex_mem_dec_q.mem_size == 2'd1) ? 8'h03 :
                         (ex_mem_dec_q.mem_size == 2'd2) ? 8'h0F : 8'hFF;

  assign d_req_atomic_o = ex_mem_valid_q && ex_mem_amo_q && !flush_wb;
  assign d_atomic_size_o = ex_mem_dec_q.mem_size;
  assign d_atomic_op_o = ex_mem_amo_op_q;

  assign trap_mem = normal_mem && (!d_resp_valid_i || d_resp_error_i);
  assign trap_mem_cause = ex_mem_dec_q.mem_write ? 4'd7 : 4'd5;

  logic irq_take;
  assign irq_take = irq_valid && mem_wb_valid_q && !flush_wb &&
                    !trap_mem && !trap_ex && !mem_busy &&
                    !(ex_mem_valid_q && ex_mem_csr_q);

  logic [63:0] interrupt_pc;
  always_comb begin
    if (ex_mem_valid_q) interrupt_pc = ex_mem_pc_q;
    else if (id_ex_valid_q) interrupt_pc = id_ex_pc_q;
    else if (fib_valid) interrupt_pc = fib_pc;
    else interrupt_pc = fetch_pc;
  end

  logic pipeline_empty;
  logic trap_fetch;
  assign pipeline_empty = !fib_valid && !id_ex_valid_q && !ex_mem_valid_q &&
                          !mem_wb_valid_q;
  assign trap_fetch = fetch_fault_q && pipeline_empty && !flush_wb;

  logic trap_taken;
  assign trap_taken = trap_mem || trap_ex || trap_fetch;

  always_comb begin
    trap_i = trap_taken || irq_take;
    trap_is_interrupt = irq_take;
    trap_pc = 64'h0;
    trap_cause = 4'h0;
    trap_tval = 64'h0;
    if (trap_mem) begin
      trap_pc = ex_mem_pc_q;
      trap_cause = trap_mem_cause;
      trap_tval = ex_mem_mem_addr_q;
    end else if (trap_fetch) begin
      trap_pc = fetch_fault_pc_q;
      trap_cause = fetch_fault_cause_q;
      trap_tval = fetch_fault_pc_q;
    end else if (irq_take) begin
      trap_pc = interrupt_pc;
      trap_cause = irq_cause;
      trap_tval = 64'h0;
    end else if (trap_ex) begin
      trap_pc = id_ex_pc_q;
      trap_cause = trap_ex_cause;
      trap_tval = trap_ex_tval;
    end
  end

  assign mret_pulse = id_ex_valid_q && id_ex_dec_q.mret &&
                      !ret_illegal_local && !trap_taken && !irq_take &&
                      !flush_wb;
  assign sret_pulse = id_ex_valid_q && id_ex_dec_q.sret &&
                      !ret_illegal_local && !trap_taken && !irq_take &&
                      !flush_wb;

  assign redirect_ex = id_ex_valid_q &&
                       (redirect_candidate || flush_ex) &&
                       !target_misaligned && !trap_taken && !irq_take &&
                       !flush_wb;

  // ---------------------------------------------------------------
  // Memory stage and load extraction
  // ---------------------------------------------------------------
  assign flush_wb = mem_wb_valid_q && mem_wb_fence_i_q;

  logic [63:0] load_wdata;
  always_comb begin
    load_wdata = 64'h0;
    case (ex_mem_dec_q.mem_size)
      2'd0: load_wdata = ex_mem_dec_q.mem_unsigned
                         ? {56'h0, d_resp_rdata_i[7:0]}
                         : {{56{d_resp_rdata_i[7]}}, d_resp_rdata_i[7:0]};
      2'd1: load_wdata = ex_mem_dec_q.mem_unsigned
                         ? {48'h0, d_resp_rdata_i[15:0]}
                         : {{48{d_resp_rdata_i[15]}}, d_resp_rdata_i[15:0]};
      2'd2: load_wdata = ex_mem_dec_q.mem_unsigned
                         ? {32'h0, d_resp_rdata_i[31:0]}
                         : {{32{d_resp_rdata_i[31]}}, d_resp_rdata_i[31:0]};
      default: load_wdata = d_resp_rdata_i;
    endcase
  end

  logic [63:0] mem_wb_wdata_next;
  always_comb begin
    if (ex_mem_amo_q) begin
      mem_wb_wdata_next = amo_wb_data;
    end else if (ex_mem_sc_q) begin
      mem_wb_wdata_next = {63'h0, !ex_mem_sc_ok_q};
    end else if (ex_mem_dec_q.mem_read) begin
      mem_wb_wdata_next = load_wdata;
    end else if (ex_mem_dec_q.reg_write) begin
      mem_wb_wdata_next = ex_mem_result_q;
    end else begin
      mem_wb_wdata_next = 64'h0;
    end
  end

  // ---------------------------------------------------------------
  // Hazards and pipeline control
  // ---------------------------------------------------------------
  logic load_use_stall;
  assign load_use_stall = id_ex_valid_q && id_ex_dec_q.mem_read &&
                          id_ex_dec_q.reg_write && fib_valid &&
                          ((dec.rs1 == id_ex_dec_q.rd && dec.rs1 != 5'd0) ||
                           (dec.rs2 == id_ex_dec_q.rd && dec.rs2 != 5'd0));

  logic id_fire;
  assign id_fire = fib_valid && !load_use_stall && !redirect_ex &&
                   !trap_ex && !trap_mem && !irq_take && !flush_wb;

  assign fib_pop = id_fire;

  assign fetch_flush = flush_wb || trap_taken || irq_take || redirect_ex;
  assign fetch_flush_pc = (trap_taken || irq_take) ? trap_vector :
                          flush_wb ? (mem_wb_pc_q + 64'h4) : redirect_pc;

  always_ff @(posedge clk_i) begin
    if (!rst_ni) begin
      id_ex_valid_q <= 1'b0;
      ex_mem_valid_q <= 1'b0;
      ex_mem_csr_q <= 1'b0;
      ex_mem_amo_q <= 1'b0;
      ex_mem_amo_op_q <= 5'd0;
      ex_mem_lr_q <= 1'b0;
      ex_mem_sc_q <= 1'b0;
      ex_mem_sc_ok_q <= 1'b0;
      res_valid_q <= 1'b0;
      res_addr_q <= 64'h0;
      mem_wb_valid_q <= 1'b0;
      id_ex_dec_q <= '0;
      ex_mem_dec_q <= '0;
      mem_wb_reg_write_q <= 1'b0;
      mem_wb_rd_q <= 5'd0;
      mem_wb_fence_i_q <= 1'b0;
      id_ex_pc_q <= 64'h0;
      ex_mem_pc_q <= 64'h0;
      mem_wb_pc_q <= 64'h0;
      id_ex_instr_q <= 32'h0;
      ex_mem_instr_q <= 32'h0;
      mem_wb_instr_q <= 32'h0;
      id_ex_rs1_q <= 64'h0;
      id_ex_rs2_q <= 64'h0;
      id_ex_priv_q <= 2'b11;
      ex_mem_result_q <= 64'h0;
      ex_mem_mem_addr_q <= 64'h0;
      ex_mem_store_data_q <= 64'h0;
      ex_mem_priv_q <= 2'b11;
      mem_wb_wdata_q <= 64'h0;
      mem_wb_mem_we_q <= 1'b0;
      mem_wb_mem_re_q <= 1'b0;
      mem_wb_mem_size_q <= 2'd0;
      mem_wb_mem_addr_q <= 64'h0;
      mem_wb_mem_wdata_q <= 64'h0;
      mem_wb_mem_rdata_q <= 64'h0;
      mem_wb_priv_q <= 2'b11;
      fetch_fault_q <= 1'b0;
      fetch_fault_pc_q <= 64'h0;
      fetch_fault_cause_q <= 4'h0;
    end else begin
      if (redirect_ex || trap_taken || irq_take || flush_wb) begin
        fetch_fault_q <= 1'b0;
      end else if (fetch_fault) begin
        fetch_fault_q <= 1'b1;
        fetch_fault_pc_q <= fetch_fault_pc;
        fetch_fault_cause_q <= fetch_fault_cause;
      end

      if (trap_taken || irq_take) begin
        res_valid_q <= 1'b0;
      end else begin
        if (ex_mem_valid_q && (ex_mem_dec_q.mem_write || ex_mem_amo_q) &&
            !trap_mem) begin
          res_valid_q <= 1'b0;
        end
        if (id_ex_valid_q && id_ex_dec_q.lr && !trap_ex && !trap_mem) begin
          res_valid_q <= 1'b1;
          res_addr_q <= mmu_d_pa;
        end
        if (ex_mem_valid_q && ex_mem_lr_q && !trap_mem) begin
          res_valid_q <= 1'b1;
          res_addr_q <= ex_mem_mem_addr_q;
        end
      end

      if (flush_wb || trap_mem || irq_take) begin
        mem_wb_valid_q <= 1'b0;
      end else begin
        mem_wb_valid_q <= ex_mem_valid_q;
        mem_wb_reg_write_q <= ex_mem_dec_q.reg_write;
        mem_wb_rd_q <= ex_mem_dec_q.rd;
        mem_wb_fence_i_q <= ex_mem_dec_q.fence_i;
        mem_wb_pc_q <= ex_mem_pc_q;
        mem_wb_instr_q <= ex_mem_instr_q;
        mem_wb_wdata_q <= mem_wb_wdata_next;
        mem_wb_mem_we_q <= ex_mem_dec_q.mem_write &&
                           (!ex_mem_sc_q || ex_mem_sc_ok_q);
        mem_wb_mem_re_q <= ex_mem_dec_q.mem_read;
        mem_wb_mem_size_q <= ex_mem_dec_q.mem_size;
        mem_wb_mem_addr_q <= ex_mem_mem_addr_q;
        mem_wb_mem_wdata_q <= ex_mem_store_data_q;
        mem_wb_mem_rdata_q <= ex_mem_dec_q.mem_read ? d_resp_rdata_i : 64'h0;
        mem_wb_priv_q <= ex_mem_priv_q;
      end

      if (flush_wb || trap_taken || irq_take) begin
        ex_mem_valid_q <= 1'b0;
      end else begin
        ex_mem_valid_q <= id_ex_valid_q;
        ex_mem_csr_q <= id_ex_dec_q.csr_write || id_ex_dec_q.mret ||
                        id_ex_dec_q.sret;
        ex_mem_amo_q <= id_ex_dec_q.amo;
        ex_mem_amo_op_q <= id_ex_dec_q.amo_op;
        ex_mem_lr_q <= id_ex_dec_q.lr;
        ex_mem_sc_q <= id_ex_dec_q.sc;
        ex_mem_sc_ok_q <= sc_ok;
        ex_mem_dec_q.reg_write <= id_ex_dec_q.reg_write;
        ex_mem_dec_q.rd <= id_ex_dec_q.rd;
        ex_mem_dec_q.mem_read <= id_ex_dec_q.mem_read;
        ex_mem_dec_q.mem_write <= id_ex_dec_q.mem_write;
        ex_mem_dec_q.mem_size <= id_ex_dec_q.mem_size;
        ex_mem_dec_q.mem_unsigned <= id_ex_dec_q.mem_unsigned;
        ex_mem_dec_q.fence_i <= id_ex_dec_q.fence_i;
        ex_mem_dec_q.illegal <= id_ex_dec_q.illegal;
        ex_mem_pc_q <= id_ex_pc_q;
        ex_mem_instr_q <= id_ex_instr_q;
        ex_mem_result_q <= id_ex_dec_q.sc ? {63'h0, !sc_ok} : ex_result;
        ex_mem_mem_addr_q <= mmu_d_pa;
        ex_mem_store_data_q <= ex_store_data;
        ex_mem_priv_q <= id_ex_priv_q;
      end

      if (flush_wb || trap_taken || irq_take || redirect_ex || load_use_stall) begin
        id_ex_valid_q <= 1'b0;
      end else begin
        id_ex_valid_q <= fib_valid;
        id_ex_dec_q <= dec;
        id_ex_pc_q <= fib_pc;
        id_ex_instr_q <= fib_instr;
        id_ex_rs1_q <= id_rs1_val;
        id_ex_rs2_q <= id_rs2_val;
        id_ex_priv_q <= csr_priv;
      end
    end
  end

  // ---------------------------------------------------------------
  // Commit trace (WB)
  // ---------------------------------------------------------------
  assign trace_valid_o = mem_wb_valid_q;
  assign trace_pc_o = mem_wb_pc_q;

  assign trace_instr_o = mem_wb_instr_q;
  assign trace_rd_o = mem_wb_reg_write_q ? mem_wb_rd_q : 5'd0;
  assign trace_wdata_o = mem_wb_wdata_q;
  assign trace_mem_we_o = mem_wb_mem_we_q;
  assign trace_mem_re_o = mem_wb_mem_re_q;
  logic [63:0] trace_store_data;
  always_comb begin
    case (mem_wb_mem_size_q)
      2'd0: trace_store_data = {56'h0, mem_wb_mem_wdata_q[7:0]};
      2'd1: trace_store_data = {48'h0, mem_wb_mem_wdata_q[15:0]};
      2'd2: trace_store_data = {32'h0, mem_wb_mem_wdata_q[31:0]};
      default: trace_store_data = mem_wb_mem_wdata_q;
    endcase
  end

  assign trace_mem_addr_o = (mem_wb_mem_we_q || mem_wb_mem_re_q)
                            ? mem_wb_mem_addr_q : 64'h0;
  assign trace_mem_wdata_o = mem_wb_mem_we_q ? trace_store_data : 64'h0;
  assign trace_mem_rdata_o = mem_wb_mem_re_q ? mem_wb_mem_rdata_q : 64'h0;
  assign trace_exception_o = trap_taken ||
                             (ex_mem_valid_q && ex_mem_dec_q.illegal);
  assign trace_priv_o = mem_wb_priv_q;

endmodule
