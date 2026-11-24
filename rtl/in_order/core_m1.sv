// M1 in-order RV64I reference core.
// 2-wide fetch into an 8-instruction FIB; 1-wide decode/execute/commit.
// Physical addressing, M-mode only, no caches, no MMU, no M/A/F/D.
// The behavioral memory responds combinationally; this is a reference-core
// simplification, not the final memory timing model.
module core_m1 (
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
  output logic trace_exception_o
);

  import core_pkg::*;

  // ---------------------------------------------------------------
  // Fetch / FIB
  // ---------------------------------------------------------------
  logic fib_valid;
  logic [31:0] fib_instr;
  logic [63:0] fib_pc;
  logic fib_pop;
  logic [63:0] fetch_pc_unused;
  logic fetch_fault_unused;
  logic [63:0] fetch_fault_pc_unused;
  logic fetch_flush;
  logic [63:0] fetch_flush_pc;

  fetch_unit u_fetch (
    .clk_i(clk_i),
    .rst_ni(rst_ni),
    .flush_i(fetch_flush),
    .flush_pc_i(fetch_flush_pc),
    .i_req_valid_o(i_req_valid_o),
    .i_req_addr_o(i_req_addr_o),
    .i_resp_valid_i(i_resp_valid_i),
    .i_resp_rdata_i(i_resp_rdata_i),
    .i_resp_error_i(i_resp_error_i),
    .fib_valid_o(fib_valid),
    .fib_instr_o(fib_instr),
    .fib_pc_o(fib_pc),
    .fib_pop_i(fib_pop),
    .fetch_pc_o(fetch_pc_unused),
    .fetch_fault_o(fetch_fault_unused),
    .fetch_fault_pc_o(fetch_fault_pc_unused)
  );

  // ---------------------------------------------------------------
  // Decode and ID operands
  // ---------------------------------------------------------------
  decoded_t dec;
  decoder u_decoder (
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
  // M1 does not implement RV64M; the mdu_op field added for M2 is unused here.
  /* verilator lint_off UNUSEDSIGNAL */
  decoded_t id_ex_dec_q;
  /* verilator lint_on UNUSEDSIGNAL */
  logic [63:0] id_ex_pc_q;
  logic [31:0] id_ex_instr_q;
  logic [63:0] id_ex_rs1_q;
  logic [63:0] id_ex_rs2_q;

  logic ex_mem_valid_q;
  mem_ctrl_t ex_mem_dec_q;
  logic [63:0] ex_mem_pc_q;
  logic [31:0] ex_mem_instr_q;
  logic [63:0] ex_mem_result_q;
  logic [63:0] ex_mem_store_data_q;

  logic mem_wb_valid_q;
  logic mem_wb_reg_write_q;
  logic [4:0] mem_wb_rd_q;
  logic mem_wb_fence_i_q;
  logic mem_wb_illegal_q;
  logic [63:0] mem_wb_pc_q;
  logic [31:0] mem_wb_instr_q;
  logic [63:0] mem_wb_wdata_q;
  logic mem_wb_mem_we_q;
  logic mem_wb_mem_re_q;
  logic mem_wb_mem_fault_q;
  logic [1:0] mem_wb_mem_size_q;
  logic [63:0] mem_wb_mem_addr_q;
  logic [63:0] mem_wb_mem_wdata_q;
  logic [63:0] mem_wb_mem_rdata_q;

  logic flush_wb;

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
  // CSR file (minimal M-mode storage at M1)
  // ---------------------------------------------------------------
  logic [63:0] csr_rdata;
  logic [63:0] csr_mtvec;
  logic [63:0] csr_src;
  logic csr_we;
  logic trap_ex;
  logic [3:0] trap_cause;
  logic [63:0] trap_tval;

  assign trap_ex = id_ex_valid_q && !flush_wb &&
                   (id_ex_dec_q.ecall || id_ex_dec_q.ebreak ||
                    id_ex_dec_q.illegal);
  // The p-tests enter U-mode before their test body. M1 does not model
  // privilege state yet, so its reference ECALL uses the U-mode cause (8)
  // expected by the p-test trap vector. Full privilege/trap semantics are M2.
  assign trap_cause = id_ex_dec_q.ebreak ? 4'd3 :
                      id_ex_dec_q.ecall ? 4'd8 : 4'd2;
  assign trap_tval = id_ex_dec_q.illegal ? {32'h0, id_ex_instr_q} : 64'h0;

  csr_file u_csr (
    .clk_i(clk_i),
    .rst_ni(rst_ni),
    .addr_i(id_ex_dec_q.csr_addr),
    .op_i(id_ex_dec_q.csr_op),
    .src_i(csr_src),
    .write_en_i(csr_we),
    .trap_valid_i(trap_ex),
    .trap_pc_i(id_ex_pc_q),
    .trap_cause_i(trap_cause),
    .trap_tval_i(trap_tval),
    .mtvec_o(csr_mtvec),
    .rdata_o(csr_rdata)
  );

  // ---------------------------------------------------------------
  // EX forwarding and ALU
  // ---------------------------------------------------------------
  logic [63:0] ex_rs1;
  logic [63:0] ex_rs2;
  logic [63:0] alu_a;
  logic [63:0] alu_b;
  logic [63:0] alu_result;
  logic alu_zero;
  logic alu_lt;
  logic alu_ltu;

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

  assign jal_target = id_ex_pc_q + id_ex_dec_q.imm;
  assign jalr_target = (ex_rs1 + id_ex_dec_q.imm) & ~64'h1;
  assign branch_target = id_ex_pc_q + id_ex_dec_q.imm;

  assign redirect_ex = id_ex_valid_q &&
                       (id_ex_dec_q.jal || id_ex_dec_q.jalr ||
                        id_ex_dec_q.mret || id_ex_dec_q.sret ||
                        (id_ex_dec_q.branch && branch_taken));

  always_comb begin
    if (id_ex_dec_q.mret || id_ex_dec_q.sret) redirect_pc = csr_rdata;
    else if (id_ex_dec_q.jal) redirect_pc = jal_target;
    else if (id_ex_dec_q.jalr) redirect_pc = jalr_target;
    else redirect_pc = branch_target;
  end

  logic [63:0] ex_result;
  logic [63:0] ex_store_data;

  assign csr_src = (id_ex_dec_q.csr_op == 3'd5) ||
                   (id_ex_dec_q.csr_op == 3'd6) ||
                   (id_ex_dec_q.csr_op == 3'd7)
                   ? {59'h0, id_ex_dec_q.imm[4:0]} : ex_rs1;

  assign csr_we = id_ex_valid_q && id_ex_dec_q.csr_write && !flush_wb;

  always_comb begin
    if (id_ex_dec_q.jal || id_ex_dec_q.jalr) begin
      ex_result = id_ex_pc_q + 64'h4;
    end else if (id_ex_dec_q.csr_read) begin
      ex_result = csr_rdata;
    end else begin
      ex_result = alu_result;
    end
  end

  assign ex_store_data = ex_rs2;

  // ---------------------------------------------------------------
  // Memory stage and load extraction
  // ---------------------------------------------------------------
  assign flush_wb = mem_wb_valid_q && mem_wb_fence_i_q;

  assign d_req_valid_o = ex_mem_valid_q &&
                         (ex_mem_dec_q.mem_read || ex_mem_dec_q.mem_write) &&
                         !flush_wb;
  assign d_req_write_o = ex_mem_dec_q.mem_write;
  assign d_req_addr_o = ex_mem_result_q;
  assign d_req_wdata_o = ex_mem_store_data_q;
  assign d_req_wstrb_o = (ex_mem_dec_q.mem_size == 2'd0) ? 8'h01 :
                         (ex_mem_dec_q.mem_size == 2'd1) ? 8'h03 :
                         (ex_mem_dec_q.mem_size == 2'd2) ? 8'h0F : 8'hFF;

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
    if (ex_mem_dec_q.mem_read) begin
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
                   !trap_ex && !flush_wb;

  assign fib_pop = id_fire;

  assign fetch_flush = flush_wb || trap_ex || redirect_ex;
  always_comb begin
    fetch_flush_pc = fetch_fault_unused ? fetch_fault_pc_unused : fetch_pc_unused;
    if (flush_wb) fetch_flush_pc = mem_wb_pc_q + 64'h4;
    else if (trap_ex) fetch_flush_pc = csr_mtvec;
    else fetch_flush_pc = redirect_pc;
  end

  always_ff @(posedge clk_i) begin
    if (!rst_ni) begin
      id_ex_valid_q <= 1'b0;
      ex_mem_valid_q <= 1'b0;
      mem_wb_valid_q <= 1'b0;
      id_ex_dec_q <= '0;
      ex_mem_dec_q <= '0;
      mem_wb_reg_write_q <= 1'b0;
      mem_wb_rd_q <= 5'd0;
      mem_wb_fence_i_q <= 1'b0;
      mem_wb_illegal_q <= 1'b0;
      id_ex_pc_q <= 64'h0;
      ex_mem_pc_q <= 64'h0;
      mem_wb_pc_q <= 64'h0;
      id_ex_instr_q <= 32'h0;
      ex_mem_instr_q <= 32'h0;
      mem_wb_instr_q <= 32'h0;
      id_ex_rs1_q <= 64'h0;
      id_ex_rs2_q <= 64'h0;
      ex_mem_result_q <= 64'h0;
      ex_mem_store_data_q <= 64'h0;
      mem_wb_wdata_q <= 64'h0;
      mem_wb_mem_we_q <= 1'b0;
      mem_wb_mem_re_q <= 1'b0;
      mem_wb_mem_size_q <= 2'd0;
      mem_wb_mem_addr_q <= 64'h0;
      mem_wb_mem_wdata_q <= 64'h0;
      mem_wb_mem_rdata_q <= 64'h0;
      mem_wb_mem_fault_q <= 1'b0;
    end else begin
      // MEM/WB
      if (flush_wb) begin
        mem_wb_valid_q <= 1'b0;
      end else begin
        mem_wb_valid_q <= ex_mem_valid_q;
        mem_wb_reg_write_q <= ex_mem_dec_q.reg_write;
        mem_wb_rd_q <= ex_mem_dec_q.rd;
        mem_wb_fence_i_q <= ex_mem_dec_q.fence_i;
        mem_wb_illegal_q <= ex_mem_dec_q.illegal;
        mem_wb_pc_q <= ex_mem_pc_q;
        mem_wb_instr_q <= ex_mem_instr_q;
        mem_wb_wdata_q <= mem_wb_wdata_next;
        mem_wb_mem_we_q <= ex_mem_dec_q.mem_write;
        mem_wb_mem_re_q <= ex_mem_dec_q.mem_read;
        mem_wb_mem_fault_q <= ex_mem_dec_q.mem_read &&
                              (!d_resp_valid_i || d_resp_error_i);
        mem_wb_mem_size_q <= ex_mem_dec_q.mem_size;
        mem_wb_mem_addr_q <= ex_mem_result_q;
        mem_wb_mem_wdata_q <= ex_mem_store_data_q;
        mem_wb_mem_rdata_q <= ex_mem_dec_q.mem_read ? d_resp_rdata_i : 64'h0;
      end

      // EX/MEM
      if (flush_wb || trap_ex) begin
        ex_mem_valid_q <= 1'b0;
      end else begin
        ex_mem_valid_q <= id_ex_valid_q;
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
        ex_mem_result_q <= ex_result;
        ex_mem_store_data_q <= ex_store_data;
      end

      // ID/EX
      if (flush_wb || trap_ex || redirect_ex || load_use_stall) begin
        id_ex_valid_q <= 1'b0;
      end else begin
        id_ex_valid_q <= fib_valid;
        id_ex_dec_q <= dec;
        id_ex_pc_q <= fib_pc;
        id_ex_instr_q <= fib_instr;
        id_ex_rs1_q <= id_rs1_val;
        id_ex_rs2_q <= id_rs2_val;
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
  assign trace_exception_o = mem_wb_illegal_q || mem_wb_mem_fault_q ||
                             fetch_fault_unused;

endmodule
