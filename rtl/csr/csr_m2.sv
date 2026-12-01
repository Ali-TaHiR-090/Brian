// M2 privilege, trap, delegation, interrupt, and minimal M/S CSR implementation
// for the in-order reference core. It is not the final OoO CSR unit. MMU
// translation is M3; satp is storage only here.
module csr_m2 (
  input logic clk_i,
  input logic rst_ni,

  // CSR instruction at EX (the core serializes these instructions).
  input logic csr_req_i,
  input logic csr_write_i,
  input logic csr_write_en_i,
  input logic [11:0] csr_addr_i,
  input logic [2:0] csr_op_i,
  input logic [63:0] csr_src_i,
  output logic [63:0] csr_rdata_o,
  output logic csr_illegal_o,
  input logic [1:0] commit_count_i,

  // Trap entry: exceptions are taken at EX/MEM; interrupts at WB.
  input logic trap_i,
  input logic trap_is_interrupt_i,
  input logic [63:0] trap_pc_i,
  input logic [3:0] trap_cause_i,
  input logic [63:0] trap_tval_i,
  output logic [63:0] trap_vector_o,

  // Return instructions.
  input logic mret_i,
  input logic sret_i,

  // Platform interrupt inputs.
  input logic mtip_i,
  input logic msip_i,
  input logic meip_i,
  input logic seip_i,
  input logic [63:0] mtime_i,

  output logic irq_valid_o,
  output logic [3:0] irq_cause_o,
  output logic [1:0] priv_o,

  output logic [63:0] pmpcfg_o,
  output logic [511:0] pmpaddr_o,
  output logic [63:0] satp_o,
  output logic mstatus_sum_o,
  output logic mstatus_mxr_o,
  output logic [63:0] menvcfg_o
);

  localparam logic [11:0] CSR_SSTATUS   = 12'h100;
  localparam logic [11:0] CSR_SIE       = 12'h104;
  localparam logic [11:0] CSR_STVEC     = 12'h105;
  localparam logic [11:0] CSR_SCOUNTEREN= 12'h106;
  localparam logic [11:0] CSR_SSCRATCH  = 12'h140;
  localparam logic [11:0] CSR_SEPC      = 12'h141;
  localparam logic [11:0] CSR_SCAUSE    = 12'h142;
  localparam logic [11:0] CSR_STVAL     = 12'h143;
  localparam logic [11:0] CSR_SIP       = 12'h144;
  localparam logic [11:0] CSR_SATP      = 12'h180;
  localparam logic [11:0] CSR_MSTATUS   = 12'h300;
  localparam logic [11:0] CSR_MISA      = 12'h301;
  localparam logic [11:0] CSR_MEDELEG   = 12'h302;
  localparam logic [11:0] CSR_MIDELEG   = 12'h303;
  localparam logic [11:0] CSR_MIE       = 12'h304;
  localparam logic [11:0] CSR_MTVEC     = 12'h305;
  localparam logic [11:0] CSR_MCOUNTEREN= 12'h306;
  localparam logic [11:0] CSR_MENVCFG   = 12'h30A;
  localparam logic [11:0] CSR_STIMECMP  = 12'h14D;
  localparam logic [11:0] CSR_MSCRATCH  = 12'h340;
  localparam logic [11:0] CSR_MEPC      = 12'h341;
  localparam logic [11:0] CSR_MCAUSE    = 12'h342;
  localparam logic [11:0] CSR_MTVAL     = 12'h343;
  localparam logic [11:0] CSR_MIP       = 12'h344;
  localparam logic [11:0] CSR_PMPCFG0   = 12'h3A0;
  localparam logic [11:0] CSR_PMPCFG1   = 12'h3A1;
  localparam logic [11:0] CSR_PMPADDR0  = 12'h3B0;
  localparam logic [11:0] CSR_MCYCLE    = 12'hB00;
  localparam logic [11:0] CSR_MINSTRET  = 12'hB02;
  localparam logic [11:0] CSR_CYCLE     = 12'hC00;
  localparam logic [11:0] CSR_TIME      = 12'hC01;
  localparam logic [11:0] CSR_INSTRET   = 12'hC02;
  localparam logic [11:0] CSR_MVENDORID = 12'hF11;
  localparam logic [11:0] CSR_MARCHID   = 12'hF12;
  localparam logic [11:0] CSR_MIMPID    = 12'hF13;
  localparam logic [11:0] CSR_MHARTID   = 12'hF14;

  localparam logic [63:0] MISA_VALUE     = 64'h8000_0000_0014_1101;
  localparam logic [63:0] MSTATUS_WMASK  = 64'h0000_0000_000C_19BB;
  localparam logic [63:0] SSTATUS_WMASK  = 64'h0000_0000_000C_0122;
  localparam logic [63:0] SSTATUS_RMASK  = 64'h0000_0003_000C_0122;

  logic [1:0] priv_q;
  logic [63:0] mstatus_q;
  logic [63:0] mtvec_q;
  logic [63:0] stvec_q;
  logic [63:0] mepc_q;
  logic [63:0] sepc_q;
  logic [63:0] mcause_q;
  logic [63:0] scause_q;
  logic [63:0] mtval_q;
  logic [63:0] stval_q;
  logic [63:0] mscratch_q;
  logic [63:0] sscratch_q;
  logic [63:0] satp_q;
  logic [15:0] medeleg_q;
  logic [15:0] mideleg_q;
  logic [15:0] mie_q;
  logic mip_ssip_q;
  logic mip_stip_q;
  logic [31:0] mcounteren_q;
  logic [31:0] scounteren_q;
  logic [63:0] pmpcfg_q;
  logic [511:0] pmpaddr_q;
  logic [63:0] mcycle_q;
  logic [63:0] minstret_q;
  logic [63:0] menvcfg_q;
  logic [63:0] stimecmp_q;

  logic [15:0] mip_all;
  logic trap_to_s;
  logic [63:0] trap_base;
  logic [63:0] trap_vector;
  logic [63:0] vector_offset;
  logic [63:0] csr_old;
  logic [63:0] csr_new;
  logic csr_access_ok;
  logic csr_write_ok;
  logic [3:0] irq_cause;
  logic irq_valid;
  logic [1:0] counter_idx;

  function automatic logic counter_allowed(input logic [1:0] priv,
                                          input logic [31:0] mcen,
                                          input logic [31:0] scen,
                                          input logic [4:0] bit_idx);
    if (priv == 2'b11) return 1'b1;
    if (priv == 2'b01) return mcen[bit_idx];
    return mcen[bit_idx] && scen[bit_idx];
  endfunction

  assign priv_o = priv_q;
  assign pmpcfg_o = pmpcfg_q;
  assign pmpaddr_o = pmpaddr_q;
  assign satp_o = satp_q;
  assign mstatus_sum_o = mstatus_q[18];
  assign mstatus_mxr_o = mstatus_q[19];
  assign menvcfg_o = menvcfg_q;

  assign mip_all = {4'h0, meip_i, 1'b0, seip_i, 1'b0, mtip_i, 1'b0,
                    (mip_stip_q ||
                     (menvcfg_q[63] && (mtime_i >= stimecmp_q))),
                    1'b0, msip_i, 1'b0, mip_ssip_q, 1'b0};

  // Highest-priority enabled interrupt. M-level interrupts are taken in M;
  // S-level interrupts require delegation for S, otherwise they target M.
  always_comb begin
    irq_valid = 1'b0;
    irq_cause = 4'h0;
    if (mie_q[11] && mip_all[11]) begin
      if ((priv_q == 2'b11 && mstatus_q[3]) || (priv_q != 2'b11)) begin
        irq_valid = 1'b1;
        irq_cause = 4'd11;
      end
    end
    if (!irq_valid && mie_q[3] && mip_all[3]) begin
      if ((priv_q == 2'b11 && mstatus_q[3]) || (priv_q != 2'b11)) begin
        irq_valid = 1'b1;
        irq_cause = 4'd3;
      end
    end
    if (!irq_valid && mie_q[7] && mip_all[7]) begin
      if ((priv_q == 2'b11 && mstatus_q[3]) || (priv_q != 2'b11)) begin
        irq_valid = 1'b1;
        irq_cause = 4'd7;
      end
    end
    if (!irq_valid && mie_q[9] && mip_all[9]) begin
      if (mideleg_q[9] && priv_q != 2'b11) begin
        if ((priv_q == 2'b00) || mstatus_q[1]) begin
          irq_valid = 1'b1;
          irq_cause = 4'd9;
        end
      end else if ((priv_q == 2'b11 && mstatus_q[3]) || (priv_q != 2'b11)) begin
        irq_valid = 1'b1;
        irq_cause = 4'd9;
      end
    end
    if (!irq_valid && mie_q[1] && mip_all[1]) begin
      if (mideleg_q[1] && priv_q != 2'b11) begin
        if ((priv_q == 2'b00) || mstatus_q[1]) begin
          irq_valid = 1'b1;
          irq_cause = 4'd1;
        end
      end else if ((priv_q == 2'b11 && mstatus_q[3]) || (priv_q != 2'b11)) begin
        irq_valid = 1'b1;
        irq_cause = 4'd1;
      end
    end
    if (!irq_valid && mie_q[5] && mip_all[5]) begin
      if (mideleg_q[5] && priv_q != 2'b11) begin
        if ((priv_q == 2'b00) || mstatus_q[1]) begin
          irq_valid = 1'b1;
          irq_cause = 4'd5;
        end
      end else if ((priv_q == 2'b11 && mstatus_q[3]) || (priv_q != 2'b11)) begin
        irq_valid = 1'b1;
        irq_cause = 4'd5;
      end
    end
  end
  assign irq_valid_o = irq_valid;
  assign irq_cause_o = irq_cause;

  assign trap_to_s = (priv_q != 2'b11) &&
                     ((trap_is_interrupt_i && mideleg_q[trap_cause_i]) ||
                      (!trap_is_interrupt_i && medeleg_q[trap_cause_i]));
  assign trap_base = trap_to_s ? stvec_q : mtvec_q;
  assign vector_offset = {58'h0, trap_cause_i, 2'b00};
  assign trap_vector = trap_base + ((trap_is_interrupt_i && trap_base[1]) ?
                                    vector_offset : 64'h0);
  assign trap_vector_o = trap_vector & ~64'h3;

  // CSR access legality and write permission.
  always_comb begin
    csr_access_ok = 1'b0;
    csr_write_ok = 1'b0;
    counter_idx = 2'd0;
    case (csr_addr_i)
      CSR_SSTATUS, CSR_SIE, CSR_STVEC, CSR_SCOUNTEREN, CSR_SSCRATCH,
      CSR_SEPC, CSR_SCAUSE, CSR_STVAL, CSR_SIP, CSR_SATP,
      CSR_MSTATUS, CSR_MISA, CSR_MEDELEG, CSR_MIDELEG, CSR_MIE, CSR_MTVEC,
      CSR_MCOUNTEREN, CSR_MENVCFG, CSR_STIMECMP, CSR_MSCRATCH, CSR_MEPC,
      CSR_MCAUSE, CSR_MTVAL, CSR_MIP, CSR_PMPCFG0, CSR_PMPCFG1,
      CSR_MCYCLE, CSR_MINSTRET, CSR_MVENDORID, CSR_MARCHID,
      CSR_MIMPID, CSR_MHARTID: begin
        csr_access_ok = (priv_q == 2'b11) ||
                        (priv_q == 2'b01 && csr_addr_i[11:8] == 4'h1) ||
                        (csr_addr_i == CSR_SATP);
        csr_write_ok = (priv_q == 2'b11) ||
                       (priv_q == 2'b01 && csr_addr_i[11:8] == 4'h1) ||
                       (csr_addr_i == CSR_SATP);
      end
      default: begin
        if (csr_addr_i >= CSR_PMPADDR0 && csr_addr_i <= CSR_PMPADDR0 + 12'd7) begin
          csr_access_ok = (priv_q == 2'b11);
          csr_write_ok = (priv_q == 2'b11);
        end
      end
    endcase

    if (csr_addr_i == CSR_MISA || csr_addr_i == CSR_MVENDORID ||
        csr_addr_i == CSR_MARCHID || csr_addr_i == CSR_MIMPID ||
        csr_addr_i == CSR_MHARTID || csr_addr_i == CSR_MCYCLE ||
        csr_addr_i == CSR_MINSTRET || csr_addr_i == CSR_CYCLE ||
        csr_addr_i == CSR_TIME || csr_addr_i == CSR_INSTRET) begin
      csr_write_ok = 1'b0;
    end

    // Unprivileged counters are readable only when enabled.
    if (csr_addr_i == CSR_CYCLE || csr_addr_i == CSR_TIME ||
        csr_addr_i == CSR_INSTRET) begin
      counter_idx = (csr_addr_i == CSR_CYCLE) ? 2'd0 :
                    (csr_addr_i == CSR_TIME) ? 2'd1 : 2'd2;
      csr_access_ok = counter_allowed(priv_q, mcounteren_q, scounteren_q,
                                      {3'b000, counter_idx});
    end

    if (csr_addr_i == CSR_MCYCLE || csr_addr_i == CSR_MINSTRET) begin
      csr_access_ok = (priv_q == 2'b11);
      csr_write_ok = 1'b0;
    end
  end

  assign csr_illegal_o = csr_req_i &&
                         (!csr_access_ok || (csr_write_i && !csr_write_ok));

  always_comb begin
    csr_old = 64'h0;
    case (csr_addr_i)
      CSR_SSTATUS: csr_old = mstatus_q & SSTATUS_RMASK;
      CSR_SIE: csr_old = {48'h0, mideleg_q & mie_q};
      CSR_STVEC: csr_old = stvec_q;
      CSR_SCOUNTEREN: csr_old = {32'h0, scounteren_q};
      CSR_SSCRATCH: csr_old = sscratch_q;
      CSR_SEPC: csr_old = sepc_q;
      CSR_SCAUSE: csr_old = scause_q;
      CSR_STVAL: csr_old = stval_q;
      CSR_SIP: csr_old = {48'h0, mip_all & mideleg_q};
      CSR_SATP: csr_old = satp_q;
      CSR_MSTATUS: csr_old = mstatus_q;
      CSR_MISA: csr_old = MISA_VALUE;
      CSR_MEDELEG: csr_old = {48'h0, medeleg_q};
      CSR_MIDELEG: csr_old = {48'h0, mideleg_q};
      CSR_MIE: csr_old = {48'h0, mie_q};
      CSR_MTVEC: csr_old = mtvec_q;
      CSR_MCOUNTEREN: csr_old = {32'h0, mcounteren_q};
      CSR_MENVCFG: csr_old = menvcfg_q;
      CSR_STIMECMP: csr_old = stimecmp_q;
      CSR_MSCRATCH: csr_old = mscratch_q;
      CSR_MEPC: csr_old = mepc_q;
      CSR_MCAUSE: csr_old = mcause_q;
      CSR_MTVAL: csr_old = mtval_q;
      CSR_MIP: csr_old = {48'h0, mip_all};
      CSR_PMPCFG0: csr_old = {32'h0, pmpcfg_q[31:0]};
      CSR_PMPCFG1: csr_old = {32'h0, pmpcfg_q[63:32]};
      CSR_MCYCLE: csr_old = mcycle_q;
      CSR_MINSTRET: csr_old = minstret_q;
      CSR_CYCLE: csr_old = mcycle_q;
      CSR_TIME: csr_old = mtime_i;
      CSR_INSTRET: csr_old = minstret_q;
      CSR_MVENDORID, CSR_MARCHID, CSR_MIMPID, CSR_MHARTID: csr_old = 64'h0;
      default: begin
        if (csr_addr_i >= 12'h3B0 && csr_addr_i <= 12'h3B7) begin
          csr_old = pmpaddr_q[(csr_addr_i - 12'h3B0)*64 +: 64];
        end
      end
    endcase
  end

  always_comb begin
    case (csr_op_i)
      3'd1, 3'd5: csr_new = csr_src_i;
      3'd2, 3'd6: csr_new = csr_old | csr_src_i;
      3'd3, 3'd7: csr_new = csr_old & ~csr_src_i;
      default: csr_new = csr_old;
    endcase
  end

  assign csr_rdata_o = csr_old;

  always_ff @(posedge clk_i) begin
    if (!rst_ni) begin
      priv_q <= 2'b11;
      mstatus_q <= 64'h0000_0000_0000_1800;
      mtvec_q <= 64'h0;
      stvec_q <= 64'h0;
      mepc_q <= 64'h0;
      sepc_q <= 64'h0;
      mcause_q <= 64'h0;
      scause_q <= 64'h0;
      mtval_q <= 64'h0;
      stval_q <= 64'h0;
      mscratch_q <= 64'h0;
      sscratch_q <= 64'h0;
      satp_q <= 64'h0;
      medeleg_q <= 16'h0;
      mideleg_q <= 16'h0;
      mie_q <= 16'h0;
      mip_ssip_q <= 1'b0;
      mip_stip_q <= 1'b0;
      mcounteren_q <= 32'h0;
      scounteren_q <= 32'h0;
      pmpcfg_q <= 64'h0;
      pmpaddr_q <= 512'h0;
      mcycle_q <= 64'h0;
      minstret_q <= 64'h0;
      menvcfg_q <= 64'h0;
      stimecmp_q <= 64'hFFFFFFFFFFFFFFFF;
    end else begin
      mcycle_q <= mcycle_q + 64'h1;
      minstret_q <= minstret_q + {62'h0, commit_count_i};

      if (trap_i) begin
        if (trap_to_s) begin
          sepc_q <= trap_pc_i & ~64'h3;
          scause_q <= {trap_is_interrupt_i, 59'h0, trap_cause_i};
          stval_q <= trap_tval_i;
          mstatus_q[8] <= (priv_q == 2'b01);
          mstatus_q[5] <= mstatus_q[1];
          mstatus_q[1] <= 1'b0;
          priv_q <= 2'b01;
        end else begin
          mepc_q <= trap_pc_i & ~64'h3;
          mcause_q <= {trap_is_interrupt_i, 59'h0, trap_cause_i};
          mtval_q <= trap_tval_i;
          mstatus_q[12:11] <= priv_q;
          mstatus_q[7] <= mstatus_q[3];
          mstatus_q[3] <= 1'b0;
          priv_q <= 2'b11;
        end
      end else if (mret_i && priv_q == 2'b11) begin
        priv_q <= mstatus_q[12:11];
        mstatus_q[3] <= mstatus_q[7];
        mstatus_q[7] <= 1'b1;
        mstatus_q[12:11] <= 2'b00;
      end else if (sret_i && priv_q == 2'b01) begin
        priv_q <= {1'b0, mstatus_q[8]};
        mstatus_q[1] <= mstatus_q[5];
        mstatus_q[5] <= 1'b1;
        mstatus_q[8] <= 1'b0;
      end else if (csr_req_i && !csr_illegal_o && csr_write_en_i) begin
        case (csr_addr_i)
          CSR_SSTATUS: mstatus_q <= (mstatus_q & ~SSTATUS_WMASK) |
                                    (csr_new & SSTATUS_WMASK);
          CSR_SIE: mie_q <= (mie_q & ~mideleg_q) | (csr_new[15:0] & mideleg_q);
          CSR_STVEC: stvec_q <= {csr_new[63:2], 2'b00};
          CSR_SCOUNTEREN: scounteren_q <= csr_new[31:0];
          CSR_SSCRATCH: sscratch_q <= csr_new;
          CSR_SEPC: sepc_q <= {csr_new[63:2], 2'b00};
          CSR_SCAUSE: scause_q <= csr_new;
          CSR_STVAL: stval_q <= csr_new;
          CSR_SIP: mip_ssip_q <= csr_new[1];
          CSR_SATP: satp_q <= csr_new;
          CSR_MSTATUS: mstatus_q <= (mstatus_q & ~MSTATUS_WMASK) |
                                   (csr_new & MSTATUS_WMASK);
          CSR_MEDELEG: medeleg_q <= csr_new[15:0];
          CSR_MIDELEG: mideleg_q <= csr_new[15:0] & 16'h0222;
          CSR_MIE: mie_q <= csr_new[15:0] & 16'h0AAA;
          CSR_MTVEC: mtvec_q <= {csr_new[63:2], 2'b00} | {62'h0, csr_new[1:0]};
          CSR_MCOUNTEREN: mcounteren_q <= csr_new[31:0];
          CSR_MENVCFG: menvcfg_q <= csr_new & 64'hA000_0000_0000_0000;
          CSR_STIMECMP: stimecmp_q <= csr_new;
          CSR_MSCRATCH: mscratch_q <= csr_new;
          CSR_MEPC: mepc_q <= {csr_new[63:2], 2'b00};
          CSR_MCAUSE: mcause_q <= csr_new;
          CSR_MTVAL: mtval_q <= csr_new;
          CSR_MIP: begin
            mip_ssip_q <= csr_new[1];
            mip_stip_q <= csr_new[5];
          end
          CSR_PMPCFG0: begin
            if (!pmpcfg_q[7])  pmpcfg_q[7:0]   <= csr_new[7:0];
            if (!pmpcfg_q[15]) pmpcfg_q[15:8]  <= csr_new[15:8];
            if (!pmpcfg_q[23]) pmpcfg_q[23:16] <= csr_new[23:16];
            if (!pmpcfg_q[31]) pmpcfg_q[31:24] <= csr_new[31:24];
          end
          CSR_PMPCFG1: begin
            if (!pmpcfg_q[39]) pmpcfg_q[39:32] <= csr_new[7:0];
            if (!pmpcfg_q[47]) pmpcfg_q[47:40] <= csr_new[15:8];
            if (!pmpcfg_q[55]) pmpcfg_q[55:48] <= csr_new[23:16];
            if (!pmpcfg_q[63]) pmpcfg_q[63:56] <= csr_new[31:24];
          end
          default: begin
            if (csr_addr_i >= 12'h3B0 && csr_addr_i <= 12'h3B7) begin
              if (!pmpcfg_q[(csr_addr_i - 12'h3B0)*8 + 7]) begin
                pmpaddr_q[(csr_addr_i - 12'h3B0)*64 +: 64] <= csr_new;
              end
            end
          end
        endcase
      end
    end
  end

endmodule
