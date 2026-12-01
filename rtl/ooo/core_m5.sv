// M5 out-of-order RV64IMA core.
// 2-wide fetch/decode/rename/commit; two integer issue ports and one LSU port.
// Integer work executes out of order; memory operations issue in program order
// through one LSU queue, which keeps the v1 disambiguation conservative.
// System/CSR/atomic/fence/MMIO effects happen only at commit.
module core_m5 (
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
  output logic [1:0] trace_priv_o,

  output logic trace2_valid_o,
  output logic [63:0] trace2_pc_o,
  output logic [31:0] trace2_instr_o,
  output logic [4:0] trace2_rd_o,
  output logic [63:0] trace2_wdata_o,
  output logic trace2_mem_we_o,
  output logic trace2_mem_re_o,
  output logic [63:0] trace2_mem_addr_o,
  output logic [63:0] trace2_mem_wdata_o,
  output logic [63:0] trace2_mem_rdata_o,
  output logic trace2_exception_o,
  output logic [1:0] trace2_priv_o,

  output logic [63:0] perf_cycles_o,
  output logic [63:0] perf_commits_o,
  output logic [63:0] perf_redirects_o,
  output logic [63:0] perf_recovery_cycles_o,
  output logic [63:0] perf_undo_entries_o,
  output logic [63:0] perf_iq_full_o,
  output logic [63:0] perf_lsu_full_o,
  output logic [63:0] perf_sq_full_o,
  output logic [63:0] perf_branches_o,
  output logic [63:0] perf_mispredicts_o
);

  import core_pkg::*;
  import ooo_pkg::*;

  // ---------------------------------------------------------------
  // FIB / fetch
  // ---------------------------------------------------------------
  logic [1:0] fib_valid;
  logic [63:0] fib_pc0, fib_pc1;
  logic [31:0] fib_instr0, fib_instr1;
  logic [1:0] fib_fault;
  logic [3:0] fib_cause0, fib_cause1;
  logic [63:0] fib_tval0, fib_tval1;
  logic [1:0] fib_pop;
  logic fetch_flush;
  logic [63:0] fetch_flush_pc;
  logic [63:0] fetch_pc;
  logic [63:0] fetch_block_vaddr;
  logic [63:0] fetch_pa;
  logic mmu_i_fault;
  logic [3:0] mmu_i_cause;
  /* verilator lint_off UNUSEDSIGNAL */
  logic [63:0] mmu_i_tval;
  /* verilator lint_on UNUSEDSIGNAL */
  logic pmp_fetch_allow;

  fetch_unit_m5 u_fetch (
    .clk_i(clk_i), .rst_ni(rst_ni),
    .flush_i(fetch_flush), .flush_pc_i(fetch_flush_pc),
    .fetch_phys_addr_i(fetch_pa),
    .fetch_fault_i(mmu_i_fault || !pmp_fetch_allow),
    .fetch_fault_cause_i(mmu_i_fault ? mmu_i_cause : 4'd1),
    .i_req_valid_o(i_req_valid_o), .i_req_addr_o(i_req_addr_o),
    .i_resp_valid_i(i_resp_valid_i), .i_resp_rdata_i(i_resp_rdata_i),
    .i_resp_error_i(i_resp_error_i),
    .fib_valid_o(fib_valid),
    .fib_pc0_o(fib_pc0), .fib_pc1_o(fib_pc1),
    .fib_instr0_o(fib_instr0), .fib_instr1_o(fib_instr1),
    .fib_fault_o(fib_fault),
    .fib_cause0_o(fib_cause0), .fib_cause1_o(fib_cause1),
    .fib_tval0_o(fib_tval0), .fib_tval1_o(fib_tval1),
    .fib_pop_i(fib_pop),
    .fetch_pc_o(fetch_pc), .fetch_block_vaddr_o(fetch_block_vaddr)
  );

  // ---------------------------------------------------------------
  // CSR / privilege / MMU / PMP
  // ---------------------------------------------------------------
  logic mret_pulse, sret_pulse;
  logic trap_i, trap_is_interrupt;
  logic [63:0] trap_pc;
  logic [3:0] trap_cause;
  logic [63:0] trap_tval;
  logic [63:0] trap_vector;
  logic irq_valid;
  logic [3:0] irq_cause;
  logic [1:0] csr_priv;
  logic [63:0] pmpcfg, csr_satp;
  /* verilator lint_off UNUSEDSIGNAL */
  logic [63:0] csr_menvcfg;
  /* verilator lint_on UNUSEDSIGNAL */
  logic [511:0] pmpaddr;
  logic csr_sum, csr_mxr;

  // Commit-stage CSR control (driven later from the ROB head).
  logic csr_req;
  logic csr_write;
  logic csr_write_en;
  logic [11:0] csr_addr;
  logic [2:0] csr_op;
  logic [63:0] csr_src;
  logic [63:0] csr_rdata;
  logic csr_illegal;

  csr_m2 u_csr (
    .clk_i(clk_i), .rst_ni(rst_ni),
    .csr_req_i(csr_req), .csr_write_i(csr_write),
    .csr_write_en_i(csr_write_en),
    .csr_addr_i(csr_addr), .csr_op_i(csr_op), .csr_src_i(csr_src),
    .csr_rdata_o(csr_rdata), .csr_illegal_o(csr_illegal),
    .commit_count_i(commit_count),
    .trap_i(trap_i), .trap_is_interrupt_i(trap_is_interrupt),
    .trap_pc_i(trap_pc), .trap_cause_i(trap_cause),
    .trap_tval_i(trap_tval), .trap_vector_o(trap_vector),
    .mret_i(mret_pulse), .sret_i(sret_pulse),
    .mtip_i(mtip_i), .msip_i(msip_i), .meip_i(meip_i),
    .seip_i(seip_i), .mtime_i(mtime_i),
    .irq_valid_o(irq_valid), .irq_cause_o(irq_cause),
    .priv_o(csr_priv), .pmpcfg_o(pmpcfg), .pmpaddr_o(pmpaddr),
    .satp_o(csr_satp), .mstatus_sum_o(csr_sum),
    .mstatus_mxr_o(csr_mxr), .menvcfg_o(csr_menvcfg)
  );

  // The M5 core uses the Linux-required global-fixmap flush and CSR immediate
  // semantics in its own instance; the accepted M3 core is untouched.
  logic mmu_sfence;
  logic [63:0] mmu_sfence_va;
  logic [15:0] mmu_sfence_asid;
  logic mmu_satp_write;

  mmu #(.FLUSH_GLOBAL_ON_SFENCE(1'b1)) u_mmu_i (
    .clk_i(clk_i), .rst_ni(rst_ni),
    .satp_i(csr_satp), .priv_i(csr_priv),
    .mstatus_sum_i(csr_sum), .mstatus_mxr_i(csr_mxr),
    .va_i(fetch_block_vaddr), .access_i(2'd2),
    .sfence_i(mmu_sfence), .sfence_va_i(mmu_sfence_va),
    .sfence_asid_i(mmu_sfence_asid), .satp_write_i(mmu_satp_write),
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

  pmp u_pmp_fetch (
    .priv_i(csr_priv), .pmpcfg_i(pmpcfg), .pmpaddr_i(pmpaddr),
    .req_type_i(2'd2), .addr_i(fetch_pc), .allow_o(pmp_fetch_allow)
  );

  // ---------------------------------------------------------------
  // Decode
  // ---------------------------------------------------------------
  decoded_t dec0, dec1;
  decoder #(.CSR_IMMEDIATE(1'b1)) u_dec0 (
    .instr_i(fib_instr0), .dec_o(dec0)
  );
  decoder #(.CSR_IMMEDIATE(1'b1)) u_dec1 (
    .instr_i(fib_instr1), .dec_o(dec1)
  );

  /* verilator lint_off UNUSEDSIGNAL */
  function automatic logic is_lane_sys(input logic fault,
                                       input decoded_t d);
    is_lane_sys = fault || d.illegal || (d.csr_op != 3'd0) ||
                  d.fence || d.fence_i || d.sfence_vma ||
                  d.ecall || d.ebreak || d.mret || d.sret ||
                  d.lr || d.sc || d.amo;
  endfunction

  function automatic logic is_lane_store(input decoded_t d);
    is_lane_store = (d.mem_write && !d.sc && !d.amo);
  endfunction

  function automatic logic is_lane_load(input decoded_t d);
    is_lane_load = (d.mem_read && !d.lr && !d.sc && !d.amo);
  endfunction
  /* verilator lint_on UNUSEDSIGNAL */

  // ---------------------------------------------------------------
  // Register mapping / free list / ROB
  // ---------------------------------------------------------------
  logic [TAG_BITS-1:0] spec_rat_q [0:31];
  logic [TAG_BITS-1:0] arch_rat_q [0:31];
  logic [TAG_BITS-1:0] free_tag_q [0:FREE_DEPTH-1];
  logic [6:0] free_head_q, free_tail_q;
  logic [7:0] free_count_q;
  logic [63:0] prf_q [0:PRF_ENTRIES-1];
  logic [PRF_ENTRIES-1:0] ready_q;
  rob_entry_t rob_q [0:ROB_DEPTH-1];
  logic [6:0] rob_head_q, rob_tail_q;
  logic [6:0] rob_count_q;
  iq_entry_t int_iq_q [0:INT_IQ_DEPTH-1];
  iq_entry_t lsu_iq_q [0:LSU_IQ_DEPTH-1];
  sq_entry_t sq_q [0:SQ_DEPTH-1];
  lq_entry_t lq_q [0:LQ_DEPTH-1];
  logic [SQ_IDX_BITS-1:0] sq_head_q, sq_tail_q;
  logic [4:0] sq_count_q;
  logic [LQ_IDX_BITS-1:0] lq_head_q, lq_tail_q;
  logic [5:0] lq_count_q;

  // Next-state arrays.
  logic [TAG_BITS-1:0] spec_rat_d [0:31];
  logic [TAG_BITS-1:0] arch_rat_d [0:31];
  logic [TAG_BITS-1:0] free_tag_d [0:FREE_DEPTH-1];
  logic [6:0] free_head_d, free_tail_d;
  logic [7:0] free_count_d;
  logic [63:0] prf_d [0:PRF_ENTRIES-1];
  logic [PRF_ENTRIES-1:0] ready_d;
  rob_entry_t rob_d [0:ROB_DEPTH-1];
  logic [6:0] rob_head_d, rob_tail_d, rob_count_d;
  iq_entry_t int_iq_d [0:INT_IQ_DEPTH-1];
  iq_entry_t lsu_iq_d [0:LSU_IQ_DEPTH-1];
  sq_entry_t sq_d [0:SQ_DEPTH-1];
  lq_entry_t lq_d [0:LQ_DEPTH-1];
  logic [SQ_IDX_BITS-1:0] sq_head_d, sq_tail_d;
  logic [4:0] sq_count_d;
  logic [LQ_IDX_BITS-1:0] lq_head_d, lq_tail_d;
  logic [5:0] lq_count_d;

  function automatic logic [6:0] rob_age(input logic [6:0] idx);
    rob_age = (idx >= rob_head_q) ? (idx - rob_head_q) :
              (idx + 7'd96 - rob_head_q);
  endfunction

  function automatic logic [63:0] prf_read(input logic [TAG_BITS-1:0] tag);
    prf_read = (tag == 8'd0) ? 64'h0 : prf_q[tag];
  endfunction

  function automatic logic tag_ready(input logic [TAG_BITS-1:0] tag);
    tag_ready = (tag == 8'd0) || ready_q[tag];
  endfunction

  function automatic logic is_device_addr(input logic [63:0] pa);
    is_device_addr = !((pa >= RAM_BASE) && (pa < RAM_BASE + 64'h0800_0000));
  endfunction

  function automatic logic is_valid_mem_pa(input logic [63:0] pa);
    is_valid_mem_pa = ((pa >= RAM_BASE) && (pa < RAM_BASE + 64'h0800_0000)) ||
                      ((pa >= UART_BASE) && (pa <= UART_BASE + 64'h7)) ||
                      ((pa >= FINISHER_BASE) && (pa <= FINISHER_BASE + 64'h3)) ||
                      ((pa >= 64'h0000_0000_0200_0000) &&
                       (pa < 64'h0000_0000_0201_0000)) ||
                      ((pa >= 64'h0000_0000_0C00_0000) &&
                       (pa < 64'h0000_0000_1000_0000));
  endfunction

  function automatic logic [6:0] rob_add(input logic [6:0] idx,
                                         input logic [1:0] n);
    logic [7:0] t;
    t = {1'b0, idx} + {6'h0, n};
    if (t >= 8'd96) t = t - 8'd96;
    rob_add = t[6:0];
  endfunction

  function automatic logic [6:0] rob_prev1(input logic [6:0] idx);
    rob_prev1 = (idx == 7'd0) ? 7'd95 : (idx - 7'd1);
  endfunction

  function automatic logic [6:0] rob_prev2(input logic [6:0] idx);
    rob_prev2 = (idx >= 7'd2) ? (idx - 7'd2) : (idx + 7'd94);
  endfunction

  function automatic logic [4:0] lq_add(input logic [4:0] idx,
                                        input logic [1:0] n);
    logic [5:0] t;
    t = {1'b0, idx} + {4'h0, n};
    if (t >= 6'd24) t = t - 6'd24;
    lq_add = t[4:0];
  endfunction

  function automatic logic [4:0] lq_add6(input logic [4:0] idx,
                                         input logic [5:0] n);
    logic [5:0] t;
    t = {1'b0, idx} + n;
    if (t >= 6'd24) t = t - 6'd24;
    lq_add6 = t[4:0];
  endfunction

  logic res_valid_q;
  logic [63:0] res_addr_q;
  logic res_valid_d;
  logic [63:0] res_addr_d;

  logic rec_active_d;
  logic [6:0] rec_idx_d, rec_remaining_d, rec_tail_d, rec_final_count_d;
  logic rec_force_rat_d;
  logic [4:0] sq_keep_count;
  logic [5:0] lq_keep_count;
  logic [6:0] undo_push_count;
  logic [6:0] free_base;
  logic [TAG_BITS-1:0] u0_tag, u1_tag;
  logic [4:0] u0_rd, u1_rd;

  // ---------------------------------------------------------------
  // Global control decisions (assignments appear in the commit section).
  // ---------------------------------------------------------------
  logic rec_active;
  logic trap_taken;
  logic irq_take;
  logic flush_event;
  logic recover_req;
  logic [ROB_IDX_BITS-1:0] recover_idx;
  logic [63:0] recover_target;
  logic sys_flush_young;
  logic [63:0] sys_target_pc;
  logic launch_branch, launch_sys;

  // LSU/commit-stage data-path forward declarations (assigned below).
  logic [63:0] lsu_addr;
  logic [63:0] lsu_pa;
  logic lsu_is_store;
  logic lsu_is_load;

  // ---------------------------------------------------------------
  // Rename resource accounting and lane tags
  // ---------------------------------------------------------------
  logic lane0_valid, lane1_valid;
  logic lane0_sys, lane1_sys;
  logic lane0_int, lane1_int;
  logic lane0_lsu, lane1_lsu;
  logic lane0_store, lane1_store;
  logic lane0_has_dest, lane1_has_dest;
  logic [1:0] ren_lane_count;
  logic [4:0] int_iq_free;
  logic [3:0] lsu_iq_free;
  logic [4:0] sq_free;
  logic [7:0] free_tags_avail;
  logic [7:0] dest_need;
  logic [1:0] int_need, lsu_need;
  logic [4:0] sq_need;
  logic resources_ok;
  logic ren_fire;
  logic ren_stall;

  assign lane0_valid = fib_valid[0];
  assign lane1_valid = fib_valid[1] && fib_valid[0];
  assign lane0_sys = is_lane_sys(fib_fault[0], dec0);
  assign lane1_sys = is_lane_sys(fib_fault[1], dec1);
  assign lane0_store = is_lane_store(dec0);
  assign lane1_store = is_lane_store(dec1);
  assign lane0_has_dest = lane0_valid && dec0.reg_write && (dec0.rd != 5'd0);
  assign lane1_has_dest = lane1_valid && dec1.reg_write && (dec1.rd != 5'd0);
  assign lane0_int = lane0_valid && !lane0_sys && !dec0.mem_read &&
                     !dec0.mem_write;
  assign lane1_int = lane1_valid && !lane1_sys && !dec1.mem_read &&
                     !dec1.mem_write;
  assign lane0_lsu = lane0_valid && !lane0_sys &&
                     (dec0.mem_read || dec0.mem_write);
  assign lane1_lsu = lane1_valid && !lane1_sys &&
                     (dec1.mem_read || dec1.mem_write);
  assign ren_lane_count = {1'b0, lane0_valid} + {1'b0, lane1_valid};
  assign int_need = {1'b0, lane0_int} + {1'b0, lane1_int};
  assign lsu_need = {1'b0, lane0_lsu} + {1'b0, lane1_lsu};
  assign sq_need = {3'b000, lane0_store} + {3'b000, lane1_store};
  assign dest_need = {6'b0, lane0_has_dest} + {6'b0, lane1_has_dest};

  always_comb begin
    int_iq_free = 0;
    lsu_iq_free = 0;
    for (int i = 0; i < INT_IQ_DEPTH; i++)
      if (!int_iq_q[i].valid) int_iq_free++;
    for (int i = 0; i < LSU_IQ_DEPTH; i++)
      if (!lsu_iq_q[i].valid) lsu_iq_free++;
    sq_free = 5'd16 - sq_count_q;
    free_tags_avail = free_count_q;
    resources_ok = (ren_lane_count != 0) &&
                   (({1'b0, rob_count_q} + {6'b0, ren_lane_count}) <= 8'd96) &&
                   ({1'b0, int_iq_free} >= {4'b0, int_need}) &&
                   ({1'b0, lsu_iq_free} >= {3'b0, lsu_need}) &&
                   (sq_free >= sq_need) &&
                   (free_tags_avail >= dest_need);
  end

  assign ren_fire = lane0_valid && resources_ok && !rec_active && !trap_taken &&
                    !irq_take && !flush_event;
  assign ren_stall = lane0_valid && !resources_ok;

  // ---------------------------------------------------------------
  // Rename lane mapping and allocation payloads
  // ---------------------------------------------------------------
  logic [TAG_BITS-1:0] lane0_dest_tag, lane1_dest_tag;
  logic [TAG_BITS-1:0] lane0_old_tag, lane1_old_tag;
  logic [TAG_BITS-1:0] lane0_src1_tag, lane0_src2_tag;
  logic [TAG_BITS-1:0] lane1_src1_tag, lane1_src2_tag;
  logic [6:0] free_idx0, free_idx1;

  always_comb begin
    free_idx0 = free_head_q;
    free_idx1 = (lane0_has_dest ?
                 ((free_head_q == 7'd127) ? 7'd0 : (free_head_q + 7'd1)) :
                 free_head_q);
    lane0_dest_tag = lane0_has_dest ? free_tag_q[free_idx0] : 8'd0;
    lane1_dest_tag = lane1_has_dest ? free_tag_q[free_idx1] : 8'd0;

    lane0_old_tag = lane0_has_dest ? spec_rat_q[dec0.rd] : 8'd0;
    if (lane1_has_dest && lane0_has_dest && (dec1.rd == dec0.rd))
      lane1_old_tag = lane0_dest_tag;
    else
      lane1_old_tag = lane1_has_dest ? spec_rat_q[dec1.rd] : 8'd0;

    lane0_src1_tag = (!dec0.uses_rs1 || (dec0.rs1 == 5'd0)) ?
                     8'd0 : spec_rat_q[dec0.rs1];
    lane0_src2_tag = (!dec0.uses_rs2 || (dec0.rs2 == 5'd0)) ?
                     8'd0 : spec_rat_q[dec0.rs2];
    lane1_src1_tag = (!dec1.uses_rs1 || (dec1.rs1 == 5'd0)) ?
                     8'd0 : spec_rat_q[dec1.rs1];
    lane1_src2_tag = (!dec1.uses_rs2 || (dec1.rs2 == 5'd0)) ?
                     8'd0 : spec_rat_q[dec1.rs2];
    if (lane0_has_dest) begin
      if (dec1.uses_rs1 && (dec1.rs1 == dec0.rd))
        lane1_src1_tag = lane0_dest_tag;
      if (dec1.uses_rs2 && (dec1.rs2 == dec0.rd))
        lane1_src2_tag = lane0_dest_tag;
    end

  end

  // Free integer/LSU queue slots for the two rename lanes.
  logic [3:0] int_slot0, int_slot1;
  logic [3:0] lsu_slot0, lsu_slot1;
  logic int_slot0_found, int_slot1_found;
  logic lsu_slot0_found, lsu_slot1_found;
  always_comb begin
    int_slot0 = 4'd0;
    int_slot1 = 4'd0;
    lsu_slot0 = 4'd0;
    lsu_slot1 = 4'd0;
    int_slot0_found = 1'b0;
    int_slot1_found = 1'b0;
    lsu_slot0_found = 1'b0;
    lsu_slot1_found = 1'b0;
    for (int i = 0; i < INT_IQ_DEPTH; i++) begin
      if (!int_iq_q[i].valid) begin
        if (!int_slot0_found) begin
          int_slot0 = i[3:0];
          int_slot0_found = 1'b1;
        end else if (!int_slot1_found) begin
          int_slot1 = i[3:0];
          int_slot1_found = 1'b1;
        end
      end
    end
    for (int i = 0; i < LSU_IQ_DEPTH; i++) begin
      if (!lsu_iq_q[i].valid) begin
        if (!lsu_slot0_found) begin
          lsu_slot0 = i[3:0];
          lsu_slot0_found = 1'b1;
        end else if (!lsu_slot1_found) begin
          lsu_slot1 = i[3:0];
          lsu_slot1_found = 1'b1;
        end
      end
    end
  end

  logic [SQ_IDX_BITS-1:0] sq_alloc0, sq_alloc1;
  assign sq_alloc0 = sq_tail_q;
  assign sq_alloc1 = (lane0_store ?
                      ((sq_tail_q == 4'd15) ? 4'd0 : (sq_tail_q + 4'd1)) :
                      sq_tail_q);

  rob_entry_t alloc_rob0, alloc_rob1;
  iq_entry_t alloc_int0, alloc_int1;
  iq_entry_t alloc_lsu0, alloc_lsu1;
  always_comb begin
    alloc_rob0 = '0;
    alloc_rob0.valid = lane0_valid;
    alloc_rob0.pc = fib_pc0;
    alloc_rob0.instr = fib_instr0;
    alloc_rob0.dec = dec0;
    alloc_rob0.dest_tag = lane0_dest_tag;
    alloc_rob0.old_tag = lane0_old_tag;
    alloc_rob0.src1_tag = lane0_src1_tag;
    alloc_rob0.src2_tag = lane0_src2_tag;
    alloc_rob0.has_dest = lane0_has_dest;
    alloc_rob0.priv = csr_priv;
    alloc_rob0.done = lane0_sys || fib_fault[0] || dec0.illegal;
    alloc_rob0.exception = fib_fault[0] || dec0.illegal;
    alloc_rob0.cause = fib_fault[0] ? fib_cause0 : 4'd2;
    alloc_rob0.tval = fib_fault[0] ? fib_tval0 : {32'h0, fib_instr0};
    alloc_rob0.is_sys = lane0_sys;
    alloc_rob0.is_store = lane0_store;
    alloc_rob0.sq_idx = sq_alloc0;
    alloc_rob0.is_load = is_lane_load(dec0) && !lane0_sys;
    alloc_rob0.lq_idx = '0;
    alloc_rob0.branch = dec0.branch || dec0.jal || dec0.jalr;
    alloc_rob0.resolved = 1'b0;
    alloc_rob0.taken = 1'b0;
    alloc_rob0.target = 64'h0;
    alloc_rob0.device = 1'b0;

    alloc_rob1 = '0;
    alloc_rob1.valid = lane1_valid;
    alloc_rob1.pc = fib_pc1;
    alloc_rob1.instr = fib_instr1;
    alloc_rob1.dec = dec1;
    alloc_rob1.dest_tag = lane1_dest_tag;
    alloc_rob1.old_tag = lane1_old_tag;
    alloc_rob1.src1_tag = lane1_src1_tag;
    alloc_rob1.src2_tag = lane1_src2_tag;
    alloc_rob1.has_dest = lane1_has_dest;
    alloc_rob1.priv = csr_priv;
    alloc_rob1.done = lane1_sys || fib_fault[1] || dec1.illegal;
    alloc_rob1.exception = fib_fault[1] || dec1.illegal;
    alloc_rob1.cause = fib_fault[1] ? fib_cause1 : 4'd2;
    alloc_rob1.tval = fib_fault[1] ? fib_tval1 : {32'h0, fib_instr1};
    alloc_rob1.is_sys = lane1_sys;
    alloc_rob1.is_store = lane1_store;
    alloc_rob1.sq_idx = sq_alloc1;
    alloc_rob1.is_load = is_lane_load(dec1) && !lane1_sys;
    alloc_rob1.lq_idx = '0;
    alloc_rob1.branch = dec1.branch || dec1.jal || dec1.jalr;
    alloc_rob1.resolved = 1'b0;
    alloc_rob1.taken = 1'b0;
    alloc_rob1.target = 64'h0;
    alloc_rob1.device = 1'b0;

    alloc_int0 = '0;
    alloc_int0.valid = lane0_int;
    alloc_int0.rob_idx = rob_tail_q;
    alloc_int0.pc = fib_pc0;
    alloc_int0.instr = fib_instr0;
    alloc_int0.dec = dec0;
    alloc_int0.src1_tag = lane0_src1_tag;
    alloc_int0.src2_tag = lane0_src2_tag;
    alloc_int0.dest_tag = lane0_dest_tag;
    alloc_int0.is_mdu = (dec0.mdu_op != MDU_NONE);
    alloc_int0.sq_idx = '0;
    alloc_int0.lq_idx = '0;

    alloc_int1 = '0;
    alloc_int1.valid = lane1_int;
    alloc_int1.rob_idx = (rob_tail_q == 7'd95) ? 7'd0 :
                          (rob_tail_q + 7'd1);
    alloc_int1.pc = fib_pc1;
    alloc_int1.instr = fib_instr1;
    alloc_int1.dec = dec1;
    alloc_int1.src1_tag = lane1_src1_tag;
    alloc_int1.src2_tag = lane1_src2_tag;
    alloc_int1.dest_tag = lane1_dest_tag;
    alloc_int1.is_mdu = (dec1.mdu_op != MDU_NONE);
    alloc_int1.sq_idx = '0;
    alloc_int1.lq_idx = '0;

    alloc_lsu0 = '0;
    alloc_lsu0.valid = lane0_lsu;
    alloc_lsu0.rob_idx = rob_tail_q;
    alloc_lsu0.pc = fib_pc0;
    alloc_lsu0.instr = fib_instr0;
    alloc_lsu0.dec = dec0;
    alloc_lsu0.src1_tag = lane0_src1_tag;
    alloc_lsu0.src2_tag = lane0_src2_tag;
    alloc_lsu0.dest_tag = lane0_dest_tag;
    alloc_lsu0.is_mdu = 1'b0;
    alloc_lsu0.sq_idx = sq_alloc0;
    alloc_lsu0.lq_idx = '0;

    alloc_lsu1 = '0;
    alloc_lsu1.valid = lane1_lsu;
    alloc_lsu1.rob_idx = (rob_tail_q == 7'd95) ? 7'd0 :
                          (rob_tail_q + 7'd1);
    alloc_lsu1.pc = fib_pc1;
    alloc_lsu1.instr = fib_instr1;
    alloc_lsu1.dec = dec1;
    alloc_lsu1.src1_tag = lane1_src1_tag;
    alloc_lsu1.src2_tag = lane1_src2_tag;
    alloc_lsu1.dest_tag = lane1_dest_tag;
    alloc_lsu1.is_mdu = 1'b0;
    alloc_lsu1.sq_idx = sq_alloc1;
    alloc_lsu1.lq_idx = '0;
  end

  // ---------------------------------------------------------------
  // Integer issue queue and execute selectors
  // ---------------------------------------------------------------
  logic [3:0] int_sel0, int_sel1;
  logic int_issue0, int_issue1;
  logic [6:0] int_best_age0, int_best_age1;
  logic int_found0, int_found1;

  always_comb begin
    int_sel0 = 4'd0;
    int_sel1 = 4'd0;
    int_issue0 = 1'b0;
    int_issue1 = 1'b0;
    int_best_age0 = 7'h7F;
    int_best_age1 = 7'h7F;
    int_found0 = 1'b0;
    int_found1 = 1'b0;
    if (!rec_active && !trap_taken && !irq_take) begin
      for (int i = 0; i < INT_IQ_DEPTH; i++) begin
        if (int_iq_q[i].valid && !int_iq_q[i].is_mdu &&
            tag_ready(int_iq_q[i].src1_tag) &&
            tag_ready(int_iq_q[i].src2_tag)) begin
          if (!int_found0 || (rob_age(int_iq_q[i].rob_idx) < int_best_age0)) begin
            int_sel0 = i[3:0];
            int_best_age0 = rob_age(int_iq_q[i].rob_idx);
            int_found0 = 1'b1;
          end
        end
      end
      for (int i = 0; i < INT_IQ_DEPTH; i++) begin
        if (int_iq_q[i].valid &&
            tag_ready(int_iq_q[i].src1_tag) &&
            tag_ready(int_iq_q[i].src2_tag) &&
            (!int_found0 || (i[3:0] != int_sel0))) begin
          if (!int_found1 || (rob_age(int_iq_q[i].rob_idx) < int_best_age1)) begin
            int_sel1 = i[3:0];
            int_best_age1 = rob_age(int_iq_q[i].rob_idx);
            int_found1 = 1'b1;
          end
        end
      end
    end
    int_issue0 = int_found0;
    int_issue1 = int_found1;
  end

  /* verilator lint_off UNUSEDSIGNAL */
  iq_entry_t int0_e, int1_e;
  /* verilator lint_on UNUSEDSIGNAL */
  always_comb begin
    int0_e = int_iq_q[int_sel0];
    int1_e = int_iq_q[int_sel1];
  end

  logic [63:0] int0_a, int0_b, int1_a, int1_b;
  assign int0_a = int0_e.dec.alu_a_pc ? int0_e.pc :
                  int0_e.dec.alu_a_zero ? 64'h0 : prf_read(int0_e.src1_tag);
  assign int0_b = int0_e.dec.alu_b_imm ? int0_e.dec.imm : prf_read(int0_e.src2_tag);
  assign int1_a = int1_e.dec.alu_a_pc ? int1_e.pc :
                  int1_e.dec.alu_a_zero ? 64'h0 : prf_read(int1_e.src1_tag);
  assign int1_b = int1_e.dec.alu_b_imm ? int1_e.dec.imm : prf_read(int1_e.src2_tag);

  logic [63:0] int0_alu_result, int1_alu_result;
  logic int0_zero, int0_lt, int0_ltu;
  logic int1_zero, int1_lt, int1_ltu;
  alu u_alu0 (
    .a_i(int0_a), .b_i(int0_b), .op_i(int0_e.dec.alu_op),
    .word_op_i(int0_e.dec.word_op),
    .result_o(int0_alu_result), .zero_o(int0_zero),
    .lt_o(int0_lt), .ltu_o(int0_ltu)
  );
  alu u_alu1 (
    .a_i(int1_a), .b_i(int1_b), .op_i(int1_e.dec.alu_op),
    .word_op_i(int1_e.dec.word_op),
    .result_o(int1_alu_result), .zero_o(int1_zero),
    .lt_o(int1_lt), .ltu_o(int1_ltu)
  );
  logic [63:0] int0_mdu_result, int1_mdu_result;
  mdu u_mdu0 (
    .a_i(prf_read(int0_e.src1_tag)), .b_i(prf_read(int0_e.src2_tag)),
    .op_i(int0_e.dec.mdu_op), .result_o(int0_mdu_result)
  );
  mdu u_mdu1 (
    .a_i(prf_read(int1_e.src1_tag)), .b_i(prf_read(int1_e.src2_tag)),
    .op_i(int1_e.dec.mdu_op), .result_o(int1_mdu_result)
  );

  logic int0_taken, int1_taken;
  logic [63:0] int0_target, int1_target;
  logic int0_target_bad, int1_target_bad;
  logic int0_branch, int1_branch;
  logic [63:0] int0_result, int1_result;
  logic int0_exc, int1_exc;

  always_comb begin
    int0_taken = 1'b0;
    if (int0_e.dec.branch) begin
      case (int0_e.dec.branch_op)
        BR_EQ:  int0_taken = int0_zero;
        BR_NE:  int0_taken = !int0_zero;
        BR_LT:  int0_taken = int0_lt;
        BR_GE:  int0_taken = !int0_lt;
        BR_LTU: int0_taken = int0_ltu;
        BR_GEU: int0_taken = !int0_ltu;
        default: int0_taken = 1'b0;
      endcase
    end else if (int0_e.dec.jal || int0_e.dec.jalr) begin
      int0_taken = 1'b1;
    end
    int0_target = int0_e.dec.jalr ?
                  ((prf_read(int0_e.src1_tag) + int0_e.dec.imm) & ~64'h1) :
                  (int0_e.pc + int0_e.dec.imm);
    int0_target_bad = int0_taken && (int0_target[1:0] != 2'b00);
    int0_branch = int0_e.dec.branch || int0_e.dec.jal || int0_e.dec.jalr;

    int1_taken = 1'b0;
    if (int1_e.dec.branch) begin
      case (int1_e.dec.branch_op)
        BR_EQ:  int1_taken = int1_zero;
        BR_NE:  int1_taken = !int1_zero;
        BR_LT:  int1_taken = int1_lt;
        BR_GE:  int1_taken = !int1_lt;
        BR_LTU: int1_taken = int1_ltu;
        BR_GEU: int1_taken = !int1_ltu;
        default: int1_taken = 1'b0;
      endcase
    end else if (int1_e.dec.jal || int1_e.dec.jalr) begin
      int1_taken = 1'b1;
    end
    int1_target = int1_e.dec.jalr ?
                  ((prf_read(int1_e.src1_tag) + int1_e.dec.imm) & ~64'h1) :
                  (int1_e.pc + int1_e.dec.imm);
    int1_target_bad = int1_taken && (int1_target[1:0] != 2'b00);
    int1_branch = int1_e.dec.branch || int1_e.dec.jal || int1_e.dec.jalr;

    int0_exc = int0_target_bad;
    int1_exc = int1_target_bad;
    if (int0_e.dec.mdu_op != MDU_NONE)
      int0_result = int0_mdu_result;
    else if (int0_e.dec.jal || int0_e.dec.jalr)
      int0_result = int0_e.pc + 64'h4;
    else
      int0_result = int0_alu_result;
    if (int1_e.dec.mdu_op != MDU_NONE)
      int1_result = int1_mdu_result;
    else if (int1_e.dec.jal || int1_e.dec.jalr)
      int1_result = int1_e.pc + 64'h4;
    else
      int1_result = int1_alu_result;
  end

  logic int0_mispred, int1_mispred;
  assign int0_mispred = int_issue0 && int0_branch && int0_taken &&
                        !int0_target_bad;
  assign int1_mispred = int_issue1 && int1_branch && int1_taken &&
                        !int1_target_bad;

  // The older resolving branch wins if both redirect in one cycle.
  always_comb begin
    recover_req = 1'b0;
    recover_idx = '0;
    recover_target = 64'h0;
    if (int0_mispred) begin
      recover_req = 1'b1;
      recover_idx = int0_e.rob_idx;
      recover_target = int0_target;
    end else if (int1_mispred) begin
      recover_req = 1'b1;
      recover_idx = int1_e.rob_idx;
      recover_target = int1_target;
    end
  end

  // ---------------------------------------------------------------
  // Data MMU / PMP, shared by ordered LSU issue and commit-stage memory
  // ---------------------------------------------------------------
  logic [63:0] mmu_d_va;
  logic [1:0] mmu_d_access;
  logic mmu_d_fault;
  logic [3:0] mmu_d_cause;
  logic [63:0] mmu_d_pa;
  logic [63:0] mmu_d_tval;

  logic commit_mem_translate;
  logic [63:0] commit_mem_va;
  logic commit_mem_is_store;
  logic commit_dmem;

  assign mmu_d_va = commit_mem_translate ? commit_mem_va : lsu_addr;
  assign mmu_d_access = commit_mem_translate ?
                        (commit_mem_is_store ? 2'd1 : 2'd0) :
                        (lsu_is_store ? 2'd1 : 2'd0);

  mmu #(.FLUSH_GLOBAL_ON_SFENCE(1'b1)) u_mmu_d (
    .clk_i(clk_i), .rst_ni(rst_ni),
    .satp_i(csr_satp), .priv_i(csr_priv),
    .mstatus_sum_i(csr_sum), .mstatus_mxr_i(csr_mxr),
    .va_i(mmu_d_va), .access_i(mmu_d_access),
    .sfence_i(mmu_sfence), .sfence_va_i(mmu_sfence_va),
    .sfence_asid_i(mmu_sfence_asid), .satp_write_i(mmu_satp_write),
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

  logic pmp_data_allow;
  logic [63:0] pmp_data_addr;
  logic pmp_data_store;
  assign pmp_data_addr = commit_mem_translate ? mmu_d_pa : lsu_pa;
  assign pmp_data_store = commit_mem_translate ? commit_mem_is_store :
                          lsu_is_store;
  pmp u_pmp_data (
    .priv_i(csr_priv), .pmpcfg_i(pmpcfg), .pmpaddr_i(pmpaddr),
    .req_type_i(pmp_data_store ? 2'd1 : 2'd0),
    .addr_i(pmp_data_addr),
    .allow_o(pmp_data_allow)
  );

  // ---------------------------------------------------------------
  // LSU issue: one memory operation, always the oldest LS entry.
  // ---------------------------------------------------------------
  logic [3:0] lsu_sel;
  logic lsu_issue;
  logic [6:0] lsu_best_age;
  logic lsu_found;
  logic [6:0] barrier_age;
  logic barrier_valid;
  logic barrier_block;
  /* verilator lint_off UNUSEDSIGNAL */
  iq_entry_t lsu_e;
  /* verilator lint_on UNUSEDSIGNAL */

  always_comb begin
    lsu_sel = 4'd0;
    lsu_found = 1'b0;
    lsu_best_age = 7'h7F;
    for (int i = 0; i < LSU_IQ_DEPTH; i++) begin
      if (lsu_iq_q[i].valid) begin
        if (!lsu_found || (rob_age(lsu_iq_q[i].rob_idx) < lsu_best_age)) begin
          lsu_sel = i[3:0];
          lsu_best_age = rob_age(lsu_iq_q[i].rob_idx);
          lsu_found = 1'b1;
        end
      end
    end
  end
  always_comb begin
    lsu_e = lsu_iq_q[lsu_sel];
  end

  // Any older uncommitted system operation is a memory-order barrier for
  // younger normal loads/stores. This is deliberately stronger than needed.
  always_comb begin
    barrier_age = 7'h7F;
    barrier_valid = 1'b0;
    for (int i = 0; i < ROB_DEPTH; i++) begin
      if (rob_q[i].valid && rob_q[i].is_sys) begin
        if (!barrier_valid || (rob_age(i[6:0]) < barrier_age)) begin
          barrier_age = rob_age(i[6:0]);
          barrier_valid = 1'b1;
        end
      end
    end
  end
  assign barrier_block = lsu_found && barrier_valid &&
                         (rob_age(lsu_e.rob_idx) > barrier_age);

  logic lsu_older_store;
  always_comb begin
    lsu_older_store = 1'b0;
    for (int i = 0; i < ROB_DEPTH; i++) begin
      if (rob_q[i].valid && rob_q[i].is_store &&
          (rob_age(i[6:0]) < rob_age(lsu_e.rob_idx)))
        lsu_older_store = 1'b1;
    end
  end

  logic lsu_src1_ready, lsu_src2_ready;
  assign lsu_src1_ready = tag_ready(lsu_e.src1_tag);
  assign lsu_src2_ready = lsu_e.dec.mem_write ? tag_ready(lsu_e.src2_tag) : 1'b1;

  logic [63:0] lsu_src1_val, lsu_src2_val;
  logic [1:0] lsu_size;
  logic lsu_fault;
  logic [3:0] lsu_cause;
  logic [63:0] lsu_tval;
  logic lsu_d_req_valid;

  assign lsu_src1_val = prf_read(lsu_e.src1_tag);
  assign lsu_src2_val = prf_read(lsu_e.src2_tag);
  assign lsu_addr = lsu_src1_val + lsu_e.dec.imm;
  assign lsu_pa = mmu_d_pa;
  assign lsu_size = lsu_e.dec.mem_size;
  assign lsu_is_store = lsu_e.dec.mem_write && !lsu_e.dec.sc && !lsu_e.dec.amo;
  assign lsu_is_load = lsu_e.dec.mem_read && !lsu_e.dec.lr && !lsu_e.dec.sc &&
                       !lsu_e.dec.amo;

  logic lsu_misaligned;
  always_comb begin
    lsu_misaligned = 1'b0;
    if (lsu_is_store || lsu_is_load) begin
      case (lsu_size)
        2'd1: lsu_misaligned = lsu_addr[0];
        2'd2: lsu_misaligned = |lsu_addr[1:0];
        2'd3: lsu_misaligned = |lsu_addr[2:0];
        default: lsu_misaligned = 1'b0;
      endcase
    end
  end

  always_comb begin
    lsu_cause = 4'd0;
    lsu_tval = lsu_addr;
    if (lsu_misaligned) begin
      lsu_cause = lsu_is_store ? 4'd6 : 4'd4;
    end else if (mmu_d_fault) begin
      lsu_cause = mmu_d_cause;
      lsu_tval = mmu_d_tval;
    end else if ((lsu_is_store || lsu_is_load) && !pmp_data_allow) begin
      lsu_cause = lsu_is_store ? 4'd7 : 4'd5;
    end
    if (lsu_mem_error) begin
      lsu_cause = lsu_is_store ? 4'd7 : 4'd5;
      lsu_tval = lsu_pa;
    end
  end

  logic lsu_prefault;
  logic lsu_mem_error;
  logic lq_has_room;
  logic lsu_issue_ok;
  assign lq_has_room = (lq_count_q < 6'd24);
  assign lsu_issue_ok = lsu_found && lsu_src1_ready && lsu_src2_ready &&
                        !barrier_block && !(lsu_is_load && lsu_older_store) &&
                        (!lsu_is_load || lq_has_room) &&
                        !rec_active && !trap_taken && !irq_take &&
                        !flush_event && !commit_dmem;
  assign lsu_issue = lsu_issue_ok;
  assign lsu_prefault = lsu_misaligned || mmu_d_fault ||
                        ((lsu_is_store || lsu_is_load) && !pmp_data_allow);
  assign lsu_d_req_valid = lsu_issue && lsu_is_load && !lsu_prefault &&
                           !is_device_addr(mmu_d_pa) && !commit_dmem;
  assign lsu_mem_error = lsu_d_req_valid &&
                         (!d_resp_valid_i || d_resp_error_i);
  assign lsu_fault = lsu_prefault || lsu_mem_error;

  // Store-to-load forwarding from the committed-order store queue. Loads issue
  // after all older stores, so address/data are available for every match.
  function automatic logic [3:0] size_bytes(input logic [1:0] sz);
    size_bytes = (sz == 2'd0) ? 4'd1 :
                 (sz == 2'd1) ? 4'd2 :
                 (sz == 2'd2) ? 4'd4 : 4'd8;
  endfunction

  logic [63:0] lsu_load_raw;
  logic [63:0] lsu_load_data;
  logic [6:0] fwd_age [0:7];
  logic found_fwd [0:7];
  logic [7:0] fwd_byte [0:7];

  assign lsu_load_raw = (d_req_valid_o && !d_req_write_o && d_resp_valid_i)
                        ? d_resp_rdata_i : 64'h0;

  always_comb begin
    for (int b = 0; b < 8; b++) begin
      fwd_age[b] = 7'd0;
      found_fwd[b] = 1'b0;
      fwd_byte[b] = lsu_load_raw[8*b +: 8];
    end
    for (int s = 0; s < SQ_DEPTH; s++) begin
      if (sq_q[s].valid && sq_q[s].addr_valid && sq_q[s].data_valid &&
          (rob_age(sq_q[s].rob_idx) < rob_age(lsu_e.rob_idx))) begin
        for (int b = 0; b < 8; b++) begin
          if (((mmu_d_pa + 64'(b)) >= sq_q[s].addr) &&
              ((mmu_d_pa + 64'(b)) <
               (sq_q[s].addr + 64'(size_bytes(sq_q[s].size)))) &&
              (((mmu_d_pa + 64'(b)) - sq_q[s].addr) < 8)) begin
            if (!found_fwd[b] ||
                (rob_age(sq_q[s].rob_idx) > fwd_age[b])) begin
              found_fwd[b] = 1'b1;
              fwd_age[b] = rob_age(sq_q[s].rob_idx);
              fwd_byte[b] = sq_q[s].data[
                  6'(8*((mmu_d_pa + 64'(b)) - sq_q[s].addr)) +: 8];
            end
          end
        end
      end
    end
  end

  always_comb begin
    lsu_load_data = 64'h0;
    case (lsu_size)
      2'd0: lsu_load_data = lsu_e.dec.mem_unsigned
                            ? {56'h0, fwd_byte[0]}
                            : {{56{fwd_byte[0][7]}}, fwd_byte[0]};
      2'd1: lsu_load_data = lsu_e.dec.mem_unsigned
                            ? {48'h0, fwd_byte[1], fwd_byte[0]}
                            : {{48{fwd_byte[1][7]}}, fwd_byte[1], fwd_byte[0]};
      2'd2: lsu_load_data = lsu_e.dec.mem_unsigned
                            ? {32'h0, fwd_byte[3], fwd_byte[2],
                               fwd_byte[1], fwd_byte[0]}
                            : {{32{fwd_byte[3][7]}}, fwd_byte[3], fwd_byte[2],
                               fwd_byte[1], fwd_byte[0]};
      default: lsu_load_data = {fwd_byte[7], fwd_byte[6], fwd_byte[5],
                                fwd_byte[4], fwd_byte[3], fwd_byte[2],
                                fwd_byte[1], fwd_byte[0]};
    endcase
  end

  // ---------------------------------------------------------------
  // LSU issue payloads
  // ---------------------------------------------------------------
  logic [LQ_IDX_BITS-1:0] lq_alloc_idx;
  logic lsu_device_load;
  logic [63:0] lsu_store_data;

  assign lq_alloc_idx = lq_tail_q;
  assign lsu_device_load = lsu_issue && lsu_is_load &&
                           is_device_addr(lsu_pa);
  assign lsu_store_data = lsu_src2_val;

  // ---------------------------------------------------------------
  // Commit head and system-operation decode
  // ---------------------------------------------------------------
  /* verilator lint_off UNUSEDSIGNAL */
  rob_entry_t head_e, next_e;
  /* verilator lint_on UNUSEDSIGNAL */
  logic [ROB_IDX_BITS-1:0] head_next_idx;
  assign head_next_idx = (rob_head_q == 7'd95) ? 7'd0 : (rob_head_q + 7'd1);
  always_comb begin
    head_e = rob_q[rob_head_q];
    next_e = rob_q[head_next_idx];
  end

  logic head_csr;
  logic head_ecall;
  logic head_ebreak;
  logic head_mret;
  logic head_sret;
  logic head_fence_i;
  logic head_sfence;
  logic head_lr;
  logic head_sc;
  logic head_amo;
  logic head_store;
  logic head_load;
  logic head_device;
  logic head_ret_illegal;
  logic head_src_ready;
  logic head_unresolved;
  logic head_ready;

  assign head_csr = head_e.valid && (head_e.dec.csr_op != 3'd0);
  assign head_ecall = head_e.valid && head_e.dec.ecall;
  assign head_ebreak = head_e.valid && head_e.dec.ebreak;
  assign head_mret = head_e.valid && head_e.dec.mret;
  assign head_sret = head_e.valid && head_e.dec.sret;
  assign head_fence_i = head_e.valid && head_e.dec.fence_i;
  assign head_sfence = head_e.valid && head_e.dec.sfence_vma;
  assign head_lr = head_e.valid && head_e.dec.lr;
  assign head_sc = head_e.valid && head_e.dec.sc;
  assign head_amo = head_e.valid && head_e.dec.amo;
  assign head_store = head_e.valid && head_e.is_store;
  assign head_load = head_e.valid && head_e.is_load;
  assign head_device = head_load && head_e.device;
  assign head_ret_illegal = (head_mret && (csr_priv != 2'b11)) ||
                            (head_sret && (csr_priv != 2'b01));
  assign head_unresolved = head_e.valid && head_e.branch && !head_e.resolved;

  // CSR register source is read from the PRF at commit. Immediate CSR forms
  // do not need a source tag.
  logic head_csr_reg_src;
  assign head_csr_reg_src = head_csr &&
                            ((head_e.dec.csr_op == 3'd1) ||
                             (head_e.dec.csr_op == 3'd2) ||
                             (head_e.dec.csr_op == 3'd3)) &&
                            (head_e.dec.rs1 != 5'd0);
  assign head_src_ready = (!head_csr_reg_src || tag_ready(head_e.src1_tag)) &&
                          (!(head_lr && (head_e.dec.rs1 != 5'd0)) ||
                           tag_ready(head_e.src1_tag)) &&
                          (!(head_sc || head_amo) ||
                           (tag_ready(head_e.src1_tag) &&
                            tag_ready(head_e.src2_tag))) &&
                          (!head_sfence ||
                           (tag_ready(head_e.src1_tag) &&
                            tag_ready(head_e.src2_tag)));
  assign head_ready = head_e.valid && head_e.done && !head_unresolved &&
                      head_src_ready;

  // CSR commit bundle.
  logic [63:0] csr_src_val;
  assign csr_addr = head_mret ? 12'h341 :
                    head_sret ? 12'h141 :
                    head_e.dec.csr_addr;
  assign csr_op = head_e.dec.csr_op;
  assign csr_req = head_csr;
  assign csr_write = head_csr && head_e.dec.csr_write;
  assign csr_src_val = head_e.dec.csr_op >= 3'd5
                       ? {59'h0, head_e.dec.imm[4:0]}
                       : prf_read(head_e.src1_tag);
  assign csr_src = csr_src_val;
  assign csr_write_en = commit0 && csr_write && !csr_illegal &&
                        !trap_taken && !irq_take;

  // ---------------------------------------------------------------
  // Commit-stage memory/atomic address decode
  // ---------------------------------------------------------------
  logic [63:0] head_atomic_va, head_atomic_data;
  logic [1:0] head_atomic_size;
  logic head_atomic_misaligned;
  logic head_atomic_fault;
  logic [3:0] head_atomic_cause;
  logic [63:0] head_atomic_tval;
  logic head_atomic_is_store;

  assign head_atomic_va = prf_read(head_e.src1_tag) + head_e.dec.imm;
  assign head_atomic_data = prf_read(head_e.src2_tag);
  assign head_atomic_size = head_e.dec.mem_size;
  assign head_atomic_is_store = head_sc || head_amo;

  always_comb begin
    head_atomic_misaligned = 1'b0;
    if (head_lr || head_sc || head_amo) begin
      case (head_atomic_size)
        2'd1: head_atomic_misaligned = head_atomic_va[0];
        2'd2: head_atomic_misaligned = |head_atomic_va[1:0];
        2'd3: head_atomic_misaligned = |head_atomic_va[2:0];
        default: head_atomic_misaligned = 1'b0;
      endcase
    end
  end

  assign commit_mem_translate = head_e.valid && (head_lr || head_sc || head_amo);
  assign commit_mem_va = head_atomic_va;
  assign commit_mem_is_store = head_atomic_is_store;

  always_comb begin
    head_atomic_fault = 1'b0;
    head_atomic_cause = 4'd0;
    head_atomic_tval = head_atomic_va;
    if ((head_lr || head_sc || head_amo) && head_src_ready) begin
      if (head_atomic_misaligned) begin
        head_atomic_fault = 1'b1;
        head_atomic_cause = head_atomic_is_store ? 4'd6 : 4'd4;
      end else if (mmu_d_fault) begin
        head_atomic_fault = 1'b1;
        head_atomic_cause = mmu_d_cause;
        head_atomic_tval = mmu_d_tval;
      end else if (!pmp_data_allow) begin
        head_atomic_fault = 1'b1;
        head_atomic_cause = head_atomic_is_store ? 4'd7 : 4'd5;
      end else if (is_device_addr(mmu_d_pa)) begin
        head_atomic_fault = 1'b1;
        head_atomic_cause = head_atomic_is_store ? 4'd7 : 4'd5;
        head_atomic_tval = mmu_d_pa;
      end
    end
  end

  // ---------------------------------------------------------------
  // Commit decisions, traps, and redirects
  // ---------------------------------------------------------------
  logic head_control_csr;
  logic head_store_ok;
  logic head_normal;
  logic head_trap;
  logic [3:0] head_trap_cause;
  logic [63:0] head_trap_tval;
  logic commit0, commit1;
  logic commit0_normal, commit0_sys;
  logic commit_dmem_valid;
  logic [63:0] commit_mem_pa;
  logic [63:0] commit_wdata0, commit_wdata1;
  logic [63:0] commit_mem_addr0, commit_mem_data0, commit_mem_rdata0;

  assign head_control_csr = head_csr && head_e.dec.csr_write &&
                            ((head_e.dec.csr_addr == 12'h180) ||
                             (head_e.dec.csr_addr == 12'h300) ||
                             (head_e.dec.csr_addr == 12'h100) ||
                             (head_e.dec.csr_addr == 12'h3A0) ||
                             (head_e.dec.csr_addr == 12'h3A1) ||
                             ((head_e.dec.csr_addr >= 12'h3B0) &&
                              (head_e.dec.csr_addr <= 12'h3B7)) ||
                             (head_e.dec.csr_addr == 12'h30A));
  assign head_store_ok = !head_store || (head_e.store_ready && !head_e.exception);
  assign head_normal = head_e.valid && !head_e.is_sys;

  always_comb begin
    head_trap = 1'b0;
    head_trap_cause = 4'd0;
    head_trap_tval = 64'h0;
    if (head_e.valid && head_e.exception) begin
      head_trap = 1'b1;
      head_trap_cause = head_e.cause;
      head_trap_tval = head_e.tval;
    end else if (head_ecall) begin
      head_trap = 1'b1;
      head_trap_cause = (head_e.priv == 2'b11) ? 4'd11 :
                        (head_e.priv == 2'b01) ? 4'd9 : 4'd8;
    end else if (head_ebreak) begin
      head_trap = 1'b1;
      head_trap_cause = 4'd3;
    end else if (head_csr && csr_illegal) begin
      head_trap = 1'b1;
      head_trap_cause = 4'd2;
      head_trap_tval = {32'h0, head_e.instr};
    end else if (head_ret_illegal) begin
      head_trap = 1'b1;
      head_trap_cause = 4'd2;
      head_trap_tval = {32'h0, head_e.instr};
    end else if ((head_store || head_device) && head_e.done &&
                 head_src_ready && !is_valid_mem_pa(head_e.store_addr)) begin
      head_trap = 1'b1;
      head_trap_cause = head_store ? 4'd7 : 4'd5;
      head_trap_tval = prf_read(head_e.src1_tag) + head_e.dec.imm;
    end else if (head_atomic_fault) begin
      head_trap = 1'b1;
      head_trap_cause = head_atomic_cause;
      head_trap_tval = head_atomic_tval;
    end
  end

  // The store D response is assumed successful for the mapped M5 platform;
  // PMP/PMA and address decode are checked before commit.
  assign sys_target_pc = (head_mret || head_sret) ? csr_rdata :
                         (head_e.pc + 64'h4);
  assign sys_flush_young = commit0 &&
                           (head_mret || head_sret || head_fence_i ||
                            head_sfence || head_control_csr);

  always_comb begin
    commit0_normal = 1'b0;
    commit0_sys = 1'b0;
    if ((rob_count_q != 7'd0) && head_e.valid && !rec_active && !trap_taken &&
        !irq_take && !recover_req) begin
      if (head_normal) begin
        commit0_normal = head_e.done && !head_e.exception && !head_unresolved &&
                         head_store_ok;
      end else if (head_ready && !head_trap) begin
        commit0_sys = 1'b1;
      end
    end
    commit0 = commit0_normal || commit0_sys;
    commit1 = 1'b0;
    if (commit0_normal && (rob_count_q >= 7'd2) && next_e.valid &&
        !next_e.is_sys &&
        !next_e.is_store && !next_e.device && !next_e.exception &&
        next_e.done && !(next_e.branch && !next_e.resolved)) begin
      commit1 = 1'b1;
    end
  end

  // Commit-stage data requests. At most one LSU/commit memory access per cycle.
  assign commit_dmem_valid = commit0 &&
                             (head_store || head_device || head_lr ||
                              head_sc || head_amo);
  assign commit_dmem = (commit0 && (head_store || head_device || head_lr ||
                                    head_sc || head_amo));
  assign commit_mem_pa = head_store ? head_e.store_addr :
                         head_device ? head_e.store_addr : mmu_d_pa;

  // Arithmetic AMO new value for trace/observability.
  logic [63:0] amo_new_val;
  always_comb begin
    amo_new_val = head_atomic_data;
    case (head_e.dec.amo_op)
      5'b00000: amo_new_val = d_atomic_rdata_i + head_atomic_data;
      5'b00001: amo_new_val = head_atomic_data;
      5'b00100: amo_new_val = d_atomic_rdata_i ^ head_atomic_data;
      5'b01000: amo_new_val = d_atomic_rdata_i | head_atomic_data;
      5'b01100: amo_new_val = d_atomic_rdata_i & head_atomic_data;
      5'b10000: amo_new_val = ($signed(d_atomic_rdata_i) <
                               $signed(head_atomic_data)) ?
                              d_atomic_rdata_i : head_atomic_data;
      5'b10100: amo_new_val = ($signed(d_atomic_rdata_i) >
                               $signed(head_atomic_data)) ?
                              d_atomic_rdata_i : head_atomic_data;
      5'b11000: amo_new_val = (d_atomic_rdata_i < head_atomic_data) ?
                              d_atomic_rdata_i : head_atomic_data;
      5'b11100: amo_new_val = (d_atomic_rdata_i > head_atomic_data) ?
                              d_atomic_rdata_i : head_atomic_data;
      default: amo_new_val = head_atomic_data;
    endcase
    if (head_atomic_size == 2'd2)
      amo_new_val[63:32] = 32'h0;
  end

  logic sc_ok;
  assign sc_ok = res_valid_q && (res_addr_q == mmu_d_pa);

  // Trap/interrupt selection. The head exception has priority over interrupts.
  assign trap_taken = head_e.valid && head_trap && !rec_active;
  assign irq_take = irq_valid && !rec_active && !trap_taken &&
                    ((rob_count_q == 7'd0) ||
                     (head_e.valid && !head_e.exception && !head_trap &&
                      !head_ready));
  assign trap_i = trap_taken || irq_take;
  assign trap_is_interrupt = irq_take;
  always_comb begin
    trap_pc = 64'h0;
    trap_cause = 4'h0;
    trap_tval = 64'h0;
    if (trap_taken) begin
      trap_pc = head_e.pc;
      trap_cause = head_trap_cause;
      trap_tval = head_trap_tval;
    end else if (irq_take) begin
      trap_pc = (rob_count_q == 7'd0) ?
                (fib_valid[0] ? fib_pc0 : fetch_pc) : head_e.pc;
      trap_cause = irq_cause;
      trap_tval = 64'h0;
    end
  end

  assign flush_event = rec_active || recover_req || trap_taken || irq_take ||
                       sys_flush_young;
  assign fetch_flush = trap_taken || irq_take || recover_req ||
                       sys_flush_young;
  assign fetch_flush_pc = (trap_taken || irq_take) ? trap_vector :
                          sys_flush_young ? sys_target_pc :
                          recover_req ? recover_target : 64'h0;

  // ---------------------------------------------------------------
  // Commit trace (two lanes; each lane emits one record per cycle)
  // ---------------------------------------------------------------
  logic trace0_valid, trace1_valid;
  logic use_csr_result, use_mem_result, use_atomic_result, use_sc_result;
  assign use_csr_result = head_csr;
  assign use_mem_result = head_lr || head_device;
  assign use_atomic_result = head_amo;
  assign use_sc_result = head_sc;

  function automatic logic [63:0] extend_rdata(input logic [63:0] data,
                                              input logic [1:0] size,
                                              input logic unsigned_load);
    extend_rdata = data;
    case (size)
      2'd0: extend_rdata = unsigned_load ? {56'h0, data[7:0]} :
                                   {{56{data[7]}}, data[7:0]};
      2'd1: extend_rdata = unsigned_load ? {48'h0, data[15:0]} :
                                   {{48{data[15]}}, data[15:0]};
      2'd2: extend_rdata = unsigned_load ? {32'h0, data[31:0]} :
                                   {{32{data[31]}}, data[31:0]};
      default: extend_rdata = data;
    endcase
  endfunction

  always_comb begin
    commit_wdata0 = 64'h0;
    if (commit0) begin
      if (use_csr_result)
        commit_wdata0 = csr_rdata;
      else if (use_mem_result)
        commit_wdata0 = extend_rdata(d_resp_rdata_i, head_e.dec.mem_size,
                                     head_e.dec.mem_unsigned);
      else if (use_atomic_result)
        commit_wdata0 = (head_atomic_size == 2'd2) ?
                        extend_rdata(d_atomic_rdata_i, 2'd2, 1'b0) :
                        d_atomic_rdata_i;
      else if (use_sc_result)
        commit_wdata0 = {63'h0, !sc_ok};
      else if (head_load)
        commit_wdata0 = head_e.mem_rdata;
      else if (head_e.has_dest)
        commit_wdata0 = prf_read(head_e.dest_tag);
    end
    commit_wdata1 = 64'h0;
    if (commit1) begin
      if (next_e.is_load)
        commit_wdata1 = next_e.mem_rdata;
      else if (next_e.has_dest)
        commit_wdata1 = prf_read(next_e.dest_tag);
    end
  end

  always_comb begin
    commit_mem_addr0 = 64'h0;
    commit_mem_data0 = 64'h0;
    commit_mem_rdata0 = 64'h0;
    if (commit0) begin
      if (head_store) begin
        commit_mem_addr0 = head_e.store_addr;
        commit_mem_data0 = head_e.store_data;
      end else if (head_device || head_lr) begin
        commit_mem_addr0 = head_e.store_addr;
        commit_mem_rdata0 = d_resp_rdata_i;
      end else if (head_sc) begin
        commit_mem_addr0 = mmu_d_pa;
        commit_mem_data0 = head_atomic_data;
      end else if (head_amo) begin
        commit_mem_addr0 = mmu_d_pa;
        commit_mem_data0 = amo_new_val;
        commit_mem_rdata0 = d_atomic_rdata_i;
      end else if (head_load) begin
        commit_mem_addr0 = head_e.store_addr;
        commit_mem_rdata0 = head_e.mem_rdata;
      end
    end
  end

  assign trace0_valid = commit0 && !irq_take;
  assign trace1_valid = commit1;
  assign trace_valid_o = trace0_valid;
  assign trace_pc_o = head_e.pc;
  assign trace_instr_o = head_e.instr;
  assign trace_rd_o = (commit0 && head_e.has_dest) ? head_e.dec.rd : 5'd0;
  assign trace_wdata_o = commit_wdata0;
  assign trace_mem_we_o = commit0 && (head_store ||
                                      (head_sc && sc_ok) ||
                                      head_amo);
  assign trace_mem_re_o = commit0 && (head_load || head_device || head_lr ||
                                      head_amo);
  logic [63:0] trace_store_data0;
  always_comb begin
    case (head_atomic_size)
      2'd0: trace_store_data0 = {56'h0, commit_mem_data0[7:0]};
      2'd1: trace_store_data0 = {48'h0, commit_mem_data0[15:0]};
      2'd2: trace_store_data0 = {32'h0, commit_mem_data0[31:0]};
      default: trace_store_data0 = commit_mem_data0;
    endcase
  end
  assign trace_mem_addr_o = commit_mem_addr0;
  assign trace_mem_wdata_o = trace_mem_we_o ? trace_store_data0 : 64'h0;
  assign trace_mem_rdata_o = trace_mem_re_o ? commit_mem_rdata0 : 64'h0;
  assign trace_exception_o = trap_taken;
  assign trace_priv_o = head_e.priv;

  assign trace2_valid_o = trace1_valid;
  assign trace2_pc_o = next_e.pc;
  assign trace2_instr_o = next_e.instr;
  assign trace2_rd_o = (commit1 && next_e.has_dest) ? next_e.dec.rd : 5'd0;
  assign trace2_wdata_o = commit_wdata1;
  assign trace2_mem_we_o = 1'b0;
  assign trace2_mem_re_o = commit1 && next_e.is_load;
  assign trace2_mem_addr_o = trace2_mem_re_o ? next_e.store_addr : 64'h0;
  assign trace2_mem_wdata_o = 64'h0;
  assign trace2_mem_rdata_o = trace2_mem_re_o ? next_e.mem_rdata : 64'h0;
  assign trace2_exception_o = 1'b0;
  assign trace2_priv_o = next_e.priv;

  // ---------------------------------------------------------------
  // Recovery launch and ROB-resident undo walk
  // ---------------------------------------------------------------
  logic launch_trap, launch_any;
  logic [6:0] launch_undo_count, launch_tail, launch_final_count;
  logic [6:0] launch_keep_age;
  logic launch_keep_none, launch_force_rat;
  logic rec_active_q;
  logic [6:0] rec_idx_q, rec_remaining_q, rec_tail_q, rec_final_count_q;
  logic rec_force_rat_q;
  logic [6:0] rec_step_count;
  logic [6:0] prev_rec_idx;

  assign rec_active = rec_active_q;
  assign launch_trap = (trap_taken || irq_take) && !rec_active_q &&
                       (rob_count_q != 7'd0);
  assign launch_sys = !rec_active_q && !trap_taken && !irq_take &&
                      sys_flush_young && (rob_count_q > 7'd1);
  assign launch_branch = !rec_active_q && !trap_taken && !irq_take &&
                         !sys_flush_young && recover_req &&
                         (rob_count_q > (rob_age(recover_idx) + 7'd1));
  assign launch_any = launch_trap || launch_sys || launch_branch;

  always_comb begin
    launch_undo_count = 7'd0;
    launch_tail = rob_head_q;
    launch_final_count = 7'd0;
    launch_keep_age = 7'd0;
    launch_keep_none = 1'b0;
    launch_force_rat = 1'b0;
    if (launch_trap) begin
      launch_undo_count = rob_count_q;
      launch_tail = rob_head_q;
      launch_final_count = 7'd0;
      launch_keep_none = 1'b1;
      launch_force_rat = 1'b1;
    end else if (launch_sys) begin
      launch_undo_count = rob_count_q - 7'd1;
      launch_tail = head_next_idx;
      launch_final_count = 7'd0;
      launch_keep_age = 7'd0;
      launch_keep_none = 1'b1;
      launch_force_rat = 1'b1;
    end else if (launch_branch) begin
      launch_undo_count = rob_count_q - rob_age(recover_idx) - 7'd1;
      launch_tail = (recover_idx == 7'd95) ? 7'd0 : (recover_idx + 7'd1);
      launch_final_count = rob_age(recover_idx) + 7'd1;
      launch_keep_age = rob_age(recover_idx);
      launch_keep_none = 1'b0;
      launch_force_rat = 1'b0;
    end
  end

  assign prev_rec_idx = (rec_idx_q == 7'd0) ? 7'd95 : (rec_idx_q - 7'd1);
  assign rec_step_count = rec_active_q ?
                          ((rec_remaining_q >= 7'd2) ? 7'd2 :
                           rec_remaining_q) : 7'd0;
  
  // D-side requests: one of the ordinary LSU load or a commit-stage access.
  assign d_req_valid_o = lsu_d_req_valid ||
                         (commit_dmem_valid && (!head_amo) &&
                          (!head_sc || sc_ok));
  assign d_req_write_o = commit_dmem_valid &&
                         ((head_store) || (head_sc && sc_ok));
  assign d_req_addr_o = commit_dmem_valid ? commit_mem_pa : lsu_pa;
  assign d_req_wdata_o = head_store ? head_e.store_data :
                         ((head_sc || head_amo) ? head_atomic_data : 64'h0);
  assign d_req_wstrb_o = (head_store || head_sc) ?
                         ((head_atomic_size == 2'd0) ? 8'h01 :
                          (head_atomic_size == 2'd1) ? 8'h03 :
                          (head_atomic_size == 2'd2) ? 8'h0F : 8'hFF) :
                         (lsu_size == 2'd0) ? 8'h01 :
                         (lsu_size == 2'd1) ? 8'h03 :
                         (lsu_size == 2'd2) ? 8'h0F : 8'hFF;
  assign d_req_atomic_o = commit0 && head_amo && !head_atomic_fault;
  assign d_atomic_size_o = head_atomic_size;
  assign d_atomic_op_o = head_e.dec.amo_op;

  assign mmu_sfence = commit0 && head_sfence;
  assign mmu_sfence_va = prf_read(head_e.src1_tag);
  assign mmu_sfence_asid = prf_read(head_e.src2_tag)[15:0];
  assign mmu_satp_write = commit0 && head_csr && csr_write &&
                          (head_e.dec.csr_addr == 12'h180);
  assign mret_pulse = commit0 && head_mret && !head_ret_illegal;
  assign sret_pulse = commit0 && head_sret && !head_ret_illegal;

  // ---------------------------------------------------------------
  // Next-state update
  // ---------------------------------------------------------------
  logic [3:0] int_lane0_slot, int_lane1_slot;
  logic [3:0] lsu_lane0_slot, lsu_lane1_slot;
  assign int_lane0_slot = int_slot0;
  assign int_lane1_slot = lane0_int ? int_slot1 : int_slot0;
  assign lsu_lane0_slot = lsu_slot0;
  assign lsu_lane1_slot = lane0_lsu ? lsu_slot1 : lsu_slot0;

  logic commit0_store, commit0_load, commit0_any_dest;
  logic commit1_load, commit1_any_dest;
  logic [1:0] commit_count;
  logic [1:0] commit_lq_count;
  logic [TAG_BITS-1:0] commit_old0, commit_old1;
  logic commit_old0_valid, commit_old1_valid;

  assign commit0_store = commit0 && head_store;
  assign commit0_load = commit0 && head_load;
  assign commit0_any_dest = commit0 && head_e.has_dest;
  assign commit1_load = commit1 && next_e.is_load;
  assign commit1_any_dest = commit1 && next_e.has_dest;
  assign commit_count = {1'b0, commit0} + {1'b0, commit1};
  assign commit_lq_count = {1'b0, commit0_load} + {1'b0, commit1_load};
  assign commit_old0 = head_e.old_tag;
  assign commit_old1 = next_e.old_tag;
  assign commit_old0_valid = commit0_any_dest;
  assign commit_old1_valid = commit1_any_dest;

  // Store/load queue heads are consumed in program order by commit.
  always_comb begin
    int_iq_d = int_iq_q;
    lsu_iq_d = lsu_iq_q;
    sq_d = sq_q;
    lq_d = lq_q;
    rob_d = rob_q;
    prf_d = prf_q;
    ready_d = ready_q;
    spec_rat_d = spec_rat_q;
    arch_rat_d = arch_rat_q;
    free_tag_d = free_tag_q;
    free_head_d = free_head_q;
    free_tail_d = free_tail_q;
    free_count_d = free_count_q;
    rob_head_d = rob_head_q;
    rob_tail_d = rob_tail_q;
    rob_count_d = rob_count_q;
    sq_head_d = sq_head_q;
    sq_tail_d = sq_tail_q;
    sq_count_d = sq_count_q;
    lq_head_d = lq_head_q;
    lq_tail_d = lq_tail_q;
    lq_count_d = lq_count_q;
    res_valid_d = res_valid_q;
    res_addr_d = res_addr_q;
    rec_active_d = rec_active_q;
    rec_idx_d = rec_idx_q;
    rec_remaining_d = rec_remaining_q;
    rec_tail_d = rec_tail_q;
    rec_final_count_d = rec_final_count_q;
    rec_force_rat_d = rec_force_rat_q;
    sq_keep_count = 5'd0;
    lq_keep_count = 6'd0;
    undo_push_count = 7'd0;
    free_base = 7'd0;
    u0_tag = 8'd0;
    u1_tag = 8'd0;
    u0_rd = 5'd0;
    u1_rd = 5'd0;


    // Rename: all-or-nothing for the two available lanes.
    if (ren_fire) begin
      rob_d[rob_tail_q] = alloc_rob0;
      if (lane1_valid)
        rob_d[(rob_tail_q == 7'd95) ? 7'd0 : (rob_tail_q + 7'd1)] = alloc_rob1;

      if (lane0_int) int_iq_d[int_lane0_slot] = alloc_int0;
      if (lane1_int) int_iq_d[int_lane1_slot] = alloc_int1;
      if (lane0_lsu) lsu_iq_d[lsu_lane0_slot] = alloc_lsu0;
      if (lane1_lsu) lsu_iq_d[lsu_lane1_slot] = alloc_lsu1;

      if (lane0_store) begin
        sq_d[sq_alloc0].valid = 1'b1;
        sq_d[sq_alloc0].rob_idx = rob_tail_q;
        sq_d[sq_alloc0].addr_valid = 1'b0;
        sq_d[sq_alloc0].data_valid = 1'b0;
        sq_d[sq_alloc0].size = dec0.mem_size;
        sq_d[sq_alloc0].fault = 1'b0;
      end
      if (lane1_store) begin
        sq_d[sq_alloc1].valid = 1'b1;
        sq_d[sq_alloc1].rob_idx = (rob_tail_q == 7'd95) ? 7'd0 :
                                  (rob_tail_q + 7'd1);
        sq_d[sq_alloc1].addr_valid = 1'b0;
        sq_d[sq_alloc1].data_valid = 1'b0;
        sq_d[sq_alloc1].size = dec1.mem_size;
        sq_d[sq_alloc1].fault = 1'b0;
      end

      if (lane0_has_dest) begin
        spec_rat_d[dec0.rd] = lane0_dest_tag;
        ready_d[lane0_dest_tag] = 1'b0;
      end
      if (lane1_has_dest) begin
        spec_rat_d[dec1.rd] = lane1_dest_tag;
        ready_d[lane1_dest_tag] = 1'b0;
      end

      free_head_d = free_head_q + dest_need[6:0];
      free_count_d = free_count_q - dest_need;
      rob_tail_d = rob_add(rob_tail_q, ren_lane_count);
      rob_count_d = 7'({1'b0, rob_count_q} + {6'b0, ren_lane_count});
      sq_tail_d = sq_tail_q + sq_need[3:0];
      sq_count_d = sq_count_q + sq_need[4:0];
    end

    // Integer issue/writeback.
    if (int_issue0) begin
      rob_d[int0_e.rob_idx].done = 1'b1;
      if (int0_branch) begin
        rob_d[int0_e.rob_idx].resolved = 1'b1;
        rob_d[int0_e.rob_idx].taken = int0_taken;
        rob_d[int0_e.rob_idx].target = int0_target;
        if (int0_exc) begin
          rob_d[int0_e.rob_idx].exception = 1'b1;
          rob_d[int0_e.rob_idx].cause = 4'd0;
          rob_d[int0_e.rob_idx].tval = int0_target;
        end
      end
      if (!int0_exc && (int0_e.dest_tag != 8'd0)) begin
        prf_d[int0_e.dest_tag] = int0_result;
        ready_d[int0_e.dest_tag] = 1'b1;
      end
      int_iq_d[int_sel0].valid = 1'b0;
    end
    if (int_issue1) begin
      rob_d[int1_e.rob_idx].done = 1'b1;
      if (int1_branch) begin
        rob_d[int1_e.rob_idx].resolved = 1'b1;
        rob_d[int1_e.rob_idx].taken = int1_taken;
        rob_d[int1_e.rob_idx].target = int1_target;
        if (int1_exc) begin
          rob_d[int1_e.rob_idx].exception = 1'b1;
          rob_d[int1_e.rob_idx].cause = 4'd0;
          rob_d[int1_e.rob_idx].tval = int1_target;
        end
      end
      if (!int1_exc && (int1_e.dest_tag != 8'd0)) begin
        prf_d[int1_e.dest_tag] = int1_result;
        ready_d[int1_e.dest_tag] = 1'b1;
      end
      int_iq_d[int_sel1].valid = 1'b0;
    end

    // Ordered LSU issue/writeback.
    if (lsu_issue) begin
      rob_d[lsu_e.rob_idx].done = 1'b1;
      rob_d[lsu_e.rob_idx].store_addr = lsu_pa;
      rob_d[lsu_e.rob_idx].store_ready = !lsu_prefault;
      rob_d[lsu_e.rob_idx].store_data = lsu_store_data;
      rob_d[lsu_e.rob_idx].exception = lsu_fault;
      rob_d[lsu_e.rob_idx].cause = lsu_cause;
      rob_d[lsu_e.rob_idx].tval = lsu_tval;
      if (lsu_is_store) begin
        sq_d[lsu_e.sq_idx].addr_valid = !lsu_prefault;
        sq_d[lsu_e.sq_idx].addr = lsu_pa;
        sq_d[lsu_e.sq_idx].data_valid = !lsu_prefault;
        sq_d[lsu_e.sq_idx].data = lsu_store_data;
        sq_d[lsu_e.sq_idx].fault = lsu_prefault;
      end
      if (lsu_is_load) begin
        rob_d[lsu_e.rob_idx].is_load = 1'b1;
        rob_d[lsu_e.rob_idx].device = lsu_device_load;
        rob_d[lsu_e.rob_idx].lq_idx = lq_alloc_idx;
        if (!lsu_fault && !lsu_device_load && (lsu_e.dest_tag != 8'd0)) begin
          prf_d[lsu_e.dest_tag] = lsu_load_data;
          ready_d[lsu_e.dest_tag] = 1'b1;
        end
        rob_d[lsu_e.rob_idx].mem_rdata = lsu_load_data;
        lq_d[lq_alloc_idx].valid = 1'b1;
        lq_d[lq_alloc_idx].rob_idx = lsu_e.rob_idx;
        lq_d[lq_alloc_idx].done = 1'b1;
        lq_d[lq_alloc_idx].fault = lsu_fault;
        lq_tail_d = lq_add(lq_tail_q, 2'd1);
        lq_count_d = lq_count_q + 6'd1;
      end
      lsu_iq_d[lsu_sel].valid = 1'b0;
    end

    // Commit and architectural retirement.
    if (commit0) begin
      rob_d[rob_head_q].valid = 1'b0;
      if (commit0_any_dest) begin
        arch_rat_d[head_e.dec.rd] = head_e.dest_tag;
        if (head_e.dest_tag != 8'd0) begin
          prf_d[head_e.dest_tag] = commit_wdata0;
          ready_d[head_e.dest_tag] = 1'b1;
        end
      end
      if (head_e.has_dest) begin
        ready_d[head_e.old_tag] = 1'b0;
      end
    end
    if (commit1) begin
      rob_d[head_next_idx].valid = 1'b0;
      if (commit1_any_dest) begin
        arch_rat_d[next_e.dec.rd] = next_e.dest_tag;
        if (next_e.dest_tag != 8'd0) begin
          prf_d[next_e.dest_tag] = commit_wdata1;
          ready_d[next_e.dest_tag] = 1'b1;
        end
      end
      if (next_e.has_dest)
        ready_d[next_e.old_tag] = 1'b0;
    end
    if (commit_count != 0) begin
      rob_head_d = rob_add(rob_head_q, commit_count);
      rob_count_d = rob_count_d - {5'b0, commit_count};
      free_count_d = free_count_d +
                     {7'h0, commit_old0_valid} + {7'h0, commit_old1_valid};
      if (commit_old0_valid) begin
        free_tag_d[free_tail_d] = commit_old0;
        free_tail_d = free_tail_d + 7'd1;
      end
      if (commit_old1_valid) begin
        free_tag_d[free_tail_d] = commit_old1;
        free_tail_d = free_tail_d + 7'd1;
      end
    end
    if (commit0_store) begin
      sq_d[sq_head_q].valid = 1'b0;
      sq_head_d = sq_head_q + 4'd1;
      sq_count_d = sq_count_d - 5'd1;
    end
    if (commit_lq_count != 0) begin
      for (int i = 0; i < 2; i++) begin
        if (i[1:0] < commit_lq_count)
          lq_d[lq_add(lq_head_q, i[1:0])].valid = 1'b0;
      end
      lq_head_d = lq_add(lq_head_q, commit_lq_count);
      lq_count_d = lq_count_d - {4'b0, commit_lq_count};
    end

    // Reservation state.
    if (commit0 && head_lr) begin
      res_valid_d = 1'b1;
      res_addr_d = mmu_d_pa;
    end else if ((commit0 && (head_store || head_sc || head_amo)) ||
                 trap_taken || irq_take) begin
      res_valid_d = 1'b0;
    end

    // Launch queue invalidation: keep only entries older than the surviving
    // branch (or none for traps and serializing commits).
    if (launch_any) begin
      for (int i = 0; i < INT_IQ_DEPTH; i++) begin
        if (int_iq_d[i].valid &&
            (launch_keep_none ||
             (rob_age(int_iq_d[i].rob_idx) > launch_keep_age)))
          int_iq_d[i].valid = 1'b0;
      end
      for (int i = 0; i < LSU_IQ_DEPTH; i++) begin
        if (lsu_iq_d[i].valid &&
            (launch_keep_none ||
             (rob_age(lsu_iq_d[i].rob_idx) > launch_keep_age)))
          lsu_iq_d[i].valid = 1'b0;
      end
      sq_keep_count = 5'd0;
      for (int i = 0; i < SQ_DEPTH; i++) begin
        if (sq_q[i].valid && !launch_keep_none &&
            (rob_age(sq_q[i].rob_idx) <= launch_keep_age)) begin
          sq_keep_count = sq_keep_count + 5'd1;
        end else begin
          sq_d[i].valid = 1'b0;
        end
      end
      sq_count_d = sq_keep_count;
      sq_tail_d = sq_head_q + sq_keep_count[3:0];
      lq_keep_count = 6'd0;
      for (int i = 0; i < LQ_DEPTH; i++) begin
        if (lq_q[i].valid && !launch_keep_none &&
            (rob_age(lq_q[i].rob_idx) <= launch_keep_age)) begin
          lq_keep_count = lq_keep_count + 6'd1;
        end else begin
          lq_d[i].valid = 1'b0;
        end
      end
      lq_count_d = lq_keep_count;
      lq_tail_d = lq_add6(lq_head_q, lq_keep_count);
    end

    // Recovery FSM: start, then walk younger entries from youngest to oldest.
    if (!rec_active_q && launch_any) begin
      rec_active_d = 1'b1;
      rec_idx_d = rob_prev1(rob_tail_q);
      rec_remaining_d = launch_undo_count;
      rec_tail_d = launch_tail;
      rec_final_count_d = launch_final_count;
      rec_force_rat_d = launch_force_rat;
    end else if (rec_active_q) begin
      undo_push_count = 7'd0;
      u0_tag = rob_q[rec_idx_q].dest_tag;
      u0_rd = rob_q[rec_idx_q].dec.rd;
      u1_tag = rob_q[prev_rec_idx].dest_tag;
      u1_rd = rob_q[prev_rec_idx].dec.rd;
      if (rob_q[rec_idx_q].has_dest) undo_push_count = undo_push_count + 7'd1;
      if ((rec_remaining_q >= 7'd2) && rob_q[prev_rec_idx].has_dest)
        undo_push_count = undo_push_count + 7'd1;
      free_base = free_head_q - undo_push_count;
      if (rob_q[rec_idx_q].has_dest) begin
        spec_rat_d[u0_rd] = rob_q[rec_idx_q].old_tag;
        ready_d[u0_tag] = 1'b0;
      end
      if ((rec_remaining_q >= 7'd2) && rob_q[prev_rec_idx].has_dest) begin
        spec_rat_d[u1_rd] = rob_q[prev_rec_idx].old_tag;
        ready_d[u1_tag] = 1'b0;
      end
      // Push the older tag first so a subsequent pop sees the original order.
      if ((rec_remaining_q >= 7'd2) && rob_q[prev_rec_idx].has_dest) begin
        free_tag_d[free_base] = rob_q[prev_rec_idx].dest_tag;
        if (rob_q[rec_idx_q].has_dest)
          free_tag_d[free_base + 7'd1] = rob_q[rec_idx_q].dest_tag;
      end else if (rob_q[rec_idx_q].has_dest) begin
        free_tag_d[free_base] = rob_q[rec_idx_q].dest_tag;
      end
      free_head_d = free_base;
      free_count_d = free_count_d + {1'b0, undo_push_count};
      rob_d[rec_idx_q].valid = 1'b0;
      if (rec_remaining_q >= 7'd2) rob_d[prev_rec_idx].valid = 1'b0;

      if (rec_remaining_q <= 7'd2) begin
        rec_active_d = 1'b0;
        rec_idx_d = 7'd0;
        rec_remaining_d = 7'd0;
        rob_tail_d = rec_tail_q;
        rob_count_d = rec_final_count_q;
        if (rec_force_rat_q) spec_rat_d = arch_rat_q;
      end else begin
        rec_active_d = 1'b1;
        rec_idx_d = rob_prev2(rec_idx_q);
        rec_remaining_d = rec_remaining_q - 7'd2;
      end
    end

  end

  // ---------------------------------------------------------------
  // Sequential state
  // ---------------------------------------------------------------
  logic [63:0] cycle_q, commit_count_q, redirect_q, recovery_cycles_q;
  logic [63:0] undo_entries_q, iq_full_q, lsu_full_q, sq_full_q;
  logic [63:0] branches_q, mispredicts_q;

  assign perf_cycles_o = cycle_q;
  assign perf_commits_o = commit_count_q;
  assign perf_redirects_o = redirect_q;
  assign perf_recovery_cycles_o = recovery_cycles_q;
  assign perf_undo_entries_o = undo_entries_q;
  assign perf_iq_full_o = iq_full_q;
  assign perf_lsu_full_o = lsu_full_q;
  assign perf_sq_full_o = sq_full_q;
  assign perf_branches_o = branches_q;
  assign perf_mispredicts_o = mispredicts_q;

  assign fib_pop = {ren_fire && lane1_valid, ren_fire};







  always_ff @(posedge clk_i) begin
    if (!rst_ni) begin
      rob_head_q <= 7'd0;
      rob_tail_q <= 7'd0;
      rob_count_q <= 7'd0;
      sq_head_q <= 4'd0;
      sq_tail_q <= 4'd0;
      sq_count_q <= 5'd0;
      lq_head_q <= 5'd0;
      lq_tail_q <= 5'd0;
      lq_count_q <= 6'd0;
      free_head_q <= 7'd0;
      free_tail_q <= 7'd0;
      free_count_q <= 8'd128;
      res_valid_q <= 1'b0;
      res_addr_q <= 64'h0;
      rec_active_q <= 1'b0;
      rec_idx_q <= 7'd0;
      rec_remaining_q <= 7'd0;
      rec_tail_q <= 7'd0;
      rec_final_count_q <= 7'd0;
      rec_force_rat_q <= 1'b0;
      cycle_q <= 64'h0;
      commit_count_q <= 64'h0;
      redirect_q <= 64'h0;
      recovery_cycles_q <= 64'h0;
      undo_entries_q <= 64'h0;
      iq_full_q <= 64'h0;
      lsu_full_q <= 64'h0;
      sq_full_q <= 64'h0;
      branches_q <= 64'h0;
      mispredicts_q <= 64'h0;
      ready_q <= 160'h0;
      ready_q[31:0] <= 32'hFFFF_FFFF;
      for (int i = 0; i < 32; i++) begin
        spec_rat_q[i] <= i[7:0];
        arch_rat_q[i] <= i[7:0];
        prf_q[i] <= 64'h0;
      end
      for (int i = 0; i < FREE_DEPTH; i++)
        free_tag_q[i] <= 8'(i + 32);
      for (int i = 0; i < ROB_DEPTH; i++) rob_q[i].valid <= 1'b0;
      for (int i = 0; i < INT_IQ_DEPTH; i++) int_iq_q[i].valid <= 1'b0;
      for (int i = 0; i < LSU_IQ_DEPTH; i++) lsu_iq_q[i].valid <= 1'b0;
      for (int i = 0; i < SQ_DEPTH; i++) sq_q[i].valid <= 1'b0;
      for (int i = 0; i < LQ_DEPTH; i++) lq_q[i].valid <= 1'b0;
    end else begin
      rob_head_q <= rob_head_d;
      rob_tail_q <= rob_tail_d;
      rob_count_q <= rob_count_d;
      sq_head_q <= sq_head_d;
      sq_tail_q <= sq_tail_d;
      sq_count_q <= sq_count_d;
      lq_head_q <= lq_head_d;
      lq_tail_q <= lq_tail_d;
      lq_count_q <= lq_count_d;
      free_head_q <= free_head_d;
      free_tail_q <= free_tail_d;
      free_count_q <= free_count_d;
      res_valid_q <= res_valid_d;
      res_addr_q <= res_addr_d;
      rec_active_q <= rec_active_d;
      rec_idx_q <= rec_idx_d;
      rec_remaining_q <= rec_remaining_d;
      rec_tail_q <= rec_tail_d;
      rec_final_count_q <= rec_final_count_d;
      rec_force_rat_q <= rec_force_rat_d;
      rob_q <= rob_d;
      int_iq_q <= int_iq_d;
      lsu_iq_q <= lsu_iq_d;
      sq_q <= sq_d;
      lq_q <= lq_d;
      prf_q <= prf_d;
      ready_q <= ready_d;
      spec_rat_q <= spec_rat_d;
      arch_rat_q <= arch_rat_d;
      free_tag_q <= free_tag_d;
      cycle_q <= cycle_q + 64'd1;
      commit_count_q <= commit_count_q + {62'h0, commit_count};
      redirect_q <= redirect_q +
                    (recover_req || trap_taken || irq_take ? 64'd1 : 64'd0);
      recovery_cycles_q <= recovery_cycles_q + (rec_active ? 64'd1 : 64'd0);
      undo_entries_q <= undo_entries_q + {57'h0, rec_step_count};
      iq_full_q <= iq_full_q +
                   (ren_stall && ({1'b0, int_iq_free} < {4'b0, int_need}) ? 64'd1 : 64'd0);
      lsu_full_q <= lsu_full_q +
                    (ren_stall && ({1'b0, lsu_iq_free} < {3'b0, lsu_need}) ? 64'd1 : 64'd0);
      sq_full_q <= sq_full_q +
                   (ren_stall && (sq_free < sq_need) ? 64'd1 : 64'd0);
      branches_q <= branches_q +
                    (commit0 && head_e.branch ? 64'd1 : 64'd0) +
                    (commit1 && next_e.branch ? 64'd1 : 64'd0);
      mispredicts_q <= mispredicts_q +
                       (recover_req ? 64'd1 : 64'd0);
    end
  end

endmodule
