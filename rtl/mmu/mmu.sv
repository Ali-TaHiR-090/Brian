// M3 Sv39 translation unit: a combinational page-table walker plus a
// fully-associative TLB. One instance is used for instruction fetch and one
// for data/atomic accesses. Page-table reads use three separate combinational
// ports so a 4K/2M/1G walk needs no pipeline stall. This is reference-core
// timing, not final memory timing.
module mmu #(
  parameter int unsigned TLB_ENTRIES = 16,
  parameter bit FLUSH_GLOBAL_ON_SFENCE = 1'b0
) (
  input logic clk_i,
  input logic rst_ni,

  input logic [63:0] satp_i,
  input logic [1:0] priv_i,
  input logic mstatus_sum_i,
  input logic mstatus_mxr_i,
  input logic [63:0] va_i,
  input logic [1:0] access_i,       // 0=load, 1=store, 2=fetch
  input logic sfence_i,
  input logic [63:0] sfence_va_i,
  input logic [15:0] sfence_asid_i,
  input logic satp_write_i,

  input logic [63:0] pmpcfg_i,
  input logic [511:0] pmpaddr_i,

  output logic [63:0] pa_o,
  output logic fault_o,
  output logic [3:0] cause_o,
  output logic [63:0] tval_o,

  output logic [63:0] ptw_addr0_o,
  output logic [63:0] ptw_addr1_o,
  output logic [63:0] ptw_addr2_o,
  input logic [63:0] ptw_rdata0_i,
  input logic [63:0] ptw_rdata1_i,
  input logic [63:0] ptw_rdata2_i,
  output logic ptw_we_o,
  output logic [63:0] ptw_waddr_o,
  output logic [63:0] ptw_wdata_o
);

  localparam logic [1:0] ACCESS_LOAD  = 2'd0;
  localparam logic [1:0] ACCESS_STORE = 2'd1;
  localparam logic [1:0] ACCESS_FETCH = 2'd2;

  localparam logic [63:0] PAGE_MASK_4K = 64'h0000_0000_0000_0FFF;
  localparam logic [63:0] PAGE_MASK_2M = 64'h0000_0000_001F_FFFF;
  localparam logic [63:0] PAGE_MASK_1G = 64'h0000_0000_3FFF_FFFF;

  logic translation_on;
  logic [43:0] satp_ppn;
  logic [15:0] satp_asid;
  logic [63:0] root_pte_addr;
  logic [8:0] vpn2;
  logic [8:0] vpn1;
  logic [8:0] vpn0;

  logic [63:0] pte2;
  logic [63:0] pte1;
  logic [63:0] pte0;
  logic pte2_leaf;
  logic pte1_leaf;
  logic pte0_leaf;
  logic pte2_valid;
  logic pte1_valid;
  logic pte0_valid;
  logic pte2_bad;
  logic pte1_bad;
  logic pte0_bad;
  logic use_level2;
  logic use_level1;
  logic use_level0;
  logic walk_page_fault;
  logic walk_access_fault;
  logic [63:0] leaf_pte;
  logic [63:0] leaf_mask;
  logic [63:0] leaf_pa_base;
  logic [2:0] leaf_level;
  logic leaf_valid;
  logic [63:0] walked_pa;
  logic [3:0] walked_cause;
  logic walked_fault;
  logic walk_need_ad;
  logic pmp_read0_ok;
  logic pmp_read1_ok;
  logic pmp_read2_ok;
  logic pmp_write_ok;

  logic tlb_hit;
  logic [$clog2(TLB_ENTRIES)-1:0] tlb_hit_idx;
  logic tlb_hit_store_update;
  logic [63:0] tlb_pa;
  logic tlb_fault;
  logic [3:0] tlb_cause;
  logic fill_valid;
  logic [63:0] fill_pte;
  logic [63:0] fill_pte_addr;
  logic fill_dirty;
  logic [63:0] fill_tag;
  logic [63:0] fill_pa_base;
  logic [63:0] fill_mask;
  logic [15:0] fill_asid;
  logic fill_global;
  logic [3:0] fill_perm;
  logic [31:0] fill_counter;
  logic [$clog2(TLB_ENTRIES)-1:0] fill_index;

  logic [TLB_ENTRIES-1:0] tlb_valid_q;
  logic [63:0] tlb_tag_q [TLB_ENTRIES];
  logic [63:0] tlb_pa_base_q [TLB_ENTRIES];
  logic [63:0] tlb_mask_q [TLB_ENTRIES];
  logic [15:0] tlb_asid_q [TLB_ENTRIES];
  logic [3:0] tlb_perm_q [TLB_ENTRIES];
  logic tlb_global_q [TLB_ENTRIES];
  logic tlb_dirty_q [TLB_ENTRIES];
  logic [63:0] tlb_pte_q [TLB_ENTRIES];
  logic [63:0] tlb_pte_addr_q [TLB_ENTRIES];

  assign translation_on = (satp_i[63:60] == 4'h8) && (priv_i != 2'b11);
  assign satp_ppn = satp_i[43:0];
  assign satp_asid = satp_i[59:44];
  assign root_pte_addr = {8'h0, satp_ppn, 12'h0};
  assign vpn2 = va_i[38:30];
  assign vpn1 = va_i[29:21];
  assign vpn0 = va_i[20:12];

  assign ptw_addr0_o = root_pte_addr + {52'h0, vpn2, 3'b000};
  assign ptw_addr1_o = {8'h0, pte2[53:10], 12'h0} + {52'h0, vpn1, 3'b000};
  assign ptw_addr2_o = {8'h0, pte1[53:10], 12'h0} + {52'h0, vpn0, 3'b000};

  assign pte2 = ptw_rdata0_i;
  assign pte1 = ptw_rdata1_i;
  assign pte0 = ptw_rdata2_i;

  assign pte2_valid = pte2[0];
  assign pte1_valid = pte1[0];
  assign pte0_valid = pte0[0];
  assign pte2_leaf = pte2[1] | pte2[3];
  assign pte1_leaf = pte1[1] | pte1[3];
  assign pte0_leaf = pte0[1] | pte0[3];
  assign pte2_bad = pte2[2] && !pte2[1];
  assign pte1_bad = pte1[2] && !pte1[1];
  assign pte0_bad = pte0[2] && !pte0[1];
  assign use_level2 = pte2_valid && pte2_leaf;
  assign use_level1 = pte2_valid && !pte2_leaf && !pte2_bad &&
                      pte1_valid && pte1_leaf;
  assign use_level0 = pte2_valid && !pte2_leaf && !pte2_bad &&
                      pte1_valid && !pte1_leaf && !pte1_bad &&
                      pte0_valid && pte0_leaf;

  always_comb begin
    leaf_pte = pte0;
    leaf_mask = PAGE_MASK_4K;
    leaf_level = 3'd0;
    if (use_level2) begin
      leaf_pte = pte2;
      leaf_mask = PAGE_MASK_1G;
      leaf_level = 3'd2;
    end else if (use_level1) begin
      leaf_pte = pte1;
      leaf_mask = PAGE_MASK_2M;
      leaf_level = 3'd1;
    end
  end

  assign leaf_pa_base = {8'h0, leaf_pte[53:10], 12'h0};
  assign walked_pa = leaf_pa_base | (va_i & leaf_mask);
  assign leaf_valid = (use_level2 || use_level1 || use_level0) &&
                      !pte2_bad && !(use_level1 && pte1_bad) &&
                      !(use_level0 && pte0_bad);

  // PMP checks for page-table accesses. Page-table walks use S privilege.
  pmp u_pmp_pte0 (
    .priv_i(2'b01), .pmpcfg_i(pmpcfg_i), .pmpaddr_i(pmpaddr_i),
    .req_type_i(ACCESS_LOAD), .addr_i(ptw_addr0_o), .allow_o(pmp_read0_ok)
  );
  pmp u_pmp_pte1 (
    .priv_i(2'b01), .pmpcfg_i(pmpcfg_i), .pmpaddr_i(pmpaddr_i),
    .req_type_i(ACCESS_LOAD), .addr_i(ptw_addr1_o), .allow_o(pmp_read1_ok)
  );
  pmp u_pmp_pte2 (
    .priv_i(2'b01), .pmpcfg_i(pmpcfg_i), .pmpaddr_i(pmpaddr_i),
    .req_type_i(ACCESS_LOAD), .addr_i(ptw_addr2_o), .allow_o(pmp_read2_ok)
  );
  logic [63:0] ptw_write_addr;
  pmp u_pmp_pte_w (
    .priv_i(2'b01), .pmpcfg_i(pmpcfg_i), .pmpaddr_i(pmpaddr_i),
    .req_type_i(ACCESS_STORE), .addr_i(ptw_write_addr), .allow_o(pmp_write_ok)
  );

  always_comb begin
    walk_access_fault = 1'b0;
    if (!pmp_read0_ok) walk_access_fault = 1'b1;
    if (!pmp_read1_ok && use_level1) walk_access_fault = 1'b1;
    if (!pmp_read2_ok && use_level0) walk_access_fault = 1'b1;
  end

  always_comb begin
    walk_page_fault = 1'b0;
    if (!pte2_valid || pte2_bad) walk_page_fault = 1'b1;
    else if (pte2_leaf) begin
      // Level-2 leaf complete.
    end else begin
      if (!pte1_valid || pte1_bad) walk_page_fault = 1'b1;
      else if (!pte1_leaf) begin
        if (!pte0_valid || !pte0_leaf) walk_page_fault = 1'b1;
      end
    end
  end

  always_comb begin
    walked_fault = 1'b0;
    walked_cause = 4'd0;
    if (!translation_on) begin
      walked_fault = 1'b0;
    end else if (va_i[63:39] != {25{va_i[38]}}) begin
      walked_fault = 1'b1;
      walked_cause = (access_i == ACCESS_FETCH) ? 4'd12 :
                     (access_i == ACCESS_STORE) ? 4'd15 : 4'd13;
    end else if (walk_access_fault) begin
      walked_fault = 1'b1;
      walked_cause = (access_i == ACCESS_FETCH) ? 4'd1 :
                     (access_i == ACCESS_STORE) ? 4'd7 : 4'd5;
    end else if (walk_page_fault || !leaf_valid) begin
      walked_fault = 1'b1;
      walked_cause = (access_i == ACCESS_FETCH) ? 4'd12 :
                     (access_i == ACCESS_STORE) ? 4'd15 : 4'd13;
    end else begin
      // Permission checks.
      if (leaf_pte[4] && priv_i == 2'b01 && access_i == ACCESS_FETCH)
        walked_fault = 1'b1;
      else if (leaf_pte[4] && priv_i == 2'b01 && !mstatus_sum_i &&
               access_i != ACCESS_FETCH)
        walked_fault = 1'b1;
      else if (!leaf_pte[4] && priv_i == 2'b00)
        walked_fault = 1'b1;
      else if (access_i == ACCESS_FETCH && !leaf_pte[3])
        walked_fault = 1'b1;
      else if (access_i == ACCESS_LOAD &&
               !(leaf_pte[1] || (mstatus_mxr_i && leaf_pte[3])))
        walked_fault = 1'b1;
      else if (access_i == ACCESS_STORE && !(leaf_pte[1] && leaf_pte[2]))
        walked_fault = 1'b1;
      if (walked_fault)
        walked_cause = (access_i == ACCESS_FETCH) ? 4'd12 :
                       (access_i == ACCESS_STORE) ? 4'd15 : 4'd13;
    end
  end

  assign walk_need_ad = translation_on && !walked_fault &&
                        (!leaf_pte[6] ||
                         (access_i == ACCESS_STORE && !leaf_pte[7]));
  assign tlb_hit_store_update = tlb_hit && !tlb_fault &&
                                (access_i == ACCESS_STORE) &&
                                !tlb_dirty_q[tlb_hit_idx];
  assign ptw_we_o = pmp_write_ok &&
                    ((walk_need_ad && !tlb_hit) || tlb_hit_store_update);
  always_comb begin
    if (tlb_hit_store_update) ptw_write_addr = tlb_pte_addr_q[tlb_hit_idx];
    else if (leaf_level == 3'd2) ptw_write_addr = ptw_addr0_o;
    else if (leaf_level == 3'd1) ptw_write_addr = ptw_addr1_o;
    else ptw_write_addr = ptw_addr2_o;
  end
  assign ptw_waddr_o = ptw_write_addr;
  always_comb begin
    if (tlb_hit_store_update)
      ptw_wdata_o = tlb_pte_q[tlb_hit_idx] | (1 << 6) | (1 << 7);
    else
      ptw_wdata_o = leaf_pte | (1 << 6) |
                    ((access_i == ACCESS_STORE) ? (1 << 7) : 0);
  end

  // TLB lookup and permission checking.
  always_comb begin
    tlb_hit = 1'b0;
    tlb_pa = 64'h0;
    tlb_fault = 1'b0;
    tlb_cause = 4'd0;
    tlb_hit_idx = '0;
    if (translation_on) begin
      for (int unsigned i = 0; i < TLB_ENTRIES; i++) begin
        if (tlb_valid_q[i] &&
            (tlb_global_q[i] || tlb_asid_q[i] == satp_asid) &&
            ((va_i & ~tlb_mask_q[i]) == tlb_tag_q[i])) begin
          tlb_hit = 1'b1;
          tlb_hit_idx = i[$clog2(TLB_ENTRIES)-1:0];
          tlb_pa = tlb_pa_base_q[i] | (va_i & tlb_mask_q[i]);
          if (tlb_perm_q[i][3] == 1'b0 && priv_i == 2'b00) tlb_fault = 1'b1;
          else if (tlb_perm_q[i][3] && priv_i == 2'b01 &&
                   access_i == ACCESS_FETCH) tlb_fault = 1'b1;
          else if (tlb_perm_q[i][3] && priv_i == 2'b01 &&
                   !mstatus_sum_i && access_i != ACCESS_FETCH)
            tlb_fault = 1'b1;
          else if (access_i == ACCESS_FETCH && !tlb_perm_q[i][2])
            tlb_fault = 1'b1;
          else if (access_i == ACCESS_LOAD &&
                   !(tlb_perm_q[i][0] || (mstatus_mxr_i && tlb_perm_q[i][2])))
            tlb_fault = 1'b1;
          else if (access_i == ACCESS_STORE &&
                   !(tlb_perm_q[i][0] && tlb_perm_q[i][1]))
            tlb_fault = 1'b1;
          if (tlb_fault)
            tlb_cause = (access_i == ACCESS_FETCH) ? 4'd12 :
                        (access_i == ACCESS_STORE) ? 4'd15 : 4'd13;
        end
      end
    end
  end

  assign pa_o = !translation_on ? va_i :
                tlb_hit && !tlb_fault ? tlb_pa : walked_pa;
  assign fault_o = translation_on && (tlb_hit ? tlb_fault : walked_fault);
  assign cause_o = tlb_hit ? tlb_cause : walked_cause;
  assign tval_o = va_i;

  assign fill_valid = translation_on && !tlb_hit && !walked_fault &&
                      !walk_access_fault;
  assign fill_pte = leaf_pte | (1 << 6) |
                    ((access_i == ACCESS_STORE) ? (1 << 7) : 0);
  assign fill_pte_addr = ptw_write_addr;
  assign fill_dirty = (access_i == ACCESS_STORE);
  assign fill_tag = va_i & ~leaf_mask;
  assign fill_pa_base = leaf_pa_base;
  assign fill_mask = leaf_mask;
  assign fill_asid = satp_asid;
  assign fill_global = leaf_pte[5];
  assign fill_perm = {leaf_pte[4], leaf_pte[3], leaf_pte[2],
                      leaf_pte[1]};
  assign fill_index = fill_counter[$clog2(TLB_ENTRIES)-1:0];

  always_ff @(posedge clk_i) begin
    if (!rst_ni) begin
      tlb_valid_q <= '0;
      fill_counter <= 32'h0;
      for (int unsigned i = 0; i < TLB_ENTRIES; i++) begin
        tlb_tag_q[i] <= 64'h0;
        tlb_pa_base_q[i] <= 64'h0;
        tlb_mask_q[i] <= 64'h0;
        tlb_asid_q[i] <= 16'h0;
        tlb_perm_q[i] <= 4'h0;
        tlb_global_q[i] <= 1'b0;
        tlb_dirty_q[i] <= 1'b0;
        tlb_pte_q[i] <= 64'h0;
        tlb_pte_addr_q[i] <= 64'h0;
      end
    end else begin
      if (sfence_i || satp_write_i) begin
        for (int unsigned i = 0; i < TLB_ENTRIES; i++) begin
          if (satp_write_i ||
              ((sfence_va_i == 64'h0) && (sfence_asid_i == 16'h0))) begin
            tlb_valid_q[i] <= 1'b0;
          end else if (sfence_va_i != 64'h0) begin
            if ((sfence_va_i & ~tlb_mask_q[i]) == tlb_tag_q[i] &&
                (sfence_asid_i == 16'h0 ||
                 sfence_asid_i == tlb_asid_q[i]) &&
                (!tlb_global_q[i] || FLUSH_GLOBAL_ON_SFENCE)) begin
              tlb_valid_q[i] <= 1'b0;
            end
          end else if ((sfence_asid_i == tlb_asid_q[i]) &&
                       (!tlb_global_q[i] || FLUSH_GLOBAL_ON_SFENCE)) begin
            tlb_valid_q[i] <= 1'b0;
          end
        end
      end

      if (tlb_hit_store_update) begin
        tlb_dirty_q[tlb_hit_idx] <= 1'b1;
        tlb_pte_q[tlb_hit_idx] <= ptw_wdata_o;
      end

      if (fill_valid) begin
        tlb_valid_q[fill_index] <= 1'b1;
        tlb_tag_q[fill_index] <= fill_tag;
        tlb_pa_base_q[fill_index] <= fill_pa_base;
        tlb_mask_q[fill_index] <= fill_mask;
        tlb_asid_q[fill_index] <= fill_asid;
        tlb_perm_q[fill_index] <= fill_perm;
        tlb_global_q[fill_index] <= fill_global;
        tlb_dirty_q[fill_index] <= fill_dirty;
        tlb_pte_q[fill_index] <= fill_pte;
        tlb_pte_addr_q[fill_index] <= fill_pte_addr;
        fill_counter <= fill_counter + 32'h1;
      end
    end
  end

endmodule
