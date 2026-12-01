// M5 simulation SoC: out-of-order core_m5 with Sv39/atomics + 128 MiB RAM,
// boot ROM, UART, CLINT, PLIC, finisher, two-lane trace, and perf counters.
module m5_soc (
  input logic clk_i,
  input logic rst_ni,

  input logic load_valid_i,
  input logic [63:0] load_addr_i,
  input logic [63:0] load_wdata_i,
  input logic [7:0] load_wstrb_i,

  input logic uart_rx_valid_i,
  input logic [7:0] uart_rx_data_i,

  output logic uart_tx_valid_o,
  output logic [7:0] uart_tx_data_o,

  output logic finisher_pass_o,
  output logic finisher_fail_o,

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

  localparam logic [63:0] BOOT_ROM_BASE = 64'h0000_0000_0000_1000;
  localparam logic [63:0] BOOT_ROM_END  = 64'h0000_0000_0000_2000;
  localparam int unsigned M3_RAM_BYTES  = 134217728;
  localparam logic [63:0] M3_RAM_END    = RAM_BASE + 64'h0800_0000;
  localparam logic [63:0] CLINT_BASE    = 64'h0000_0000_0200_0000;
  localparam logic [63:0] CLINT_END     = 64'h0000_0000_0201_0000;
  localparam logic [63:0] PLIC_BASE     = 64'h0000_0000_0C00_0000;
  localparam logic [63:0] PLIC_END      = 64'h0000_0000_1000_0000;

  logic core_i_req_valid;
  logic [63:0] core_i_req_addr;
  logic core_i_resp_valid;
  logic [63:0] core_i_resp_rdata;
  logic core_i_resp_error;

  logic core_d_req_valid;
  logic core_d_req_write;
  logic [63:0] core_d_req_addr;
  logic [63:0] core_d_req_wdata;
  logic [7:0] core_d_req_wstrb;
  logic core_d_resp_valid;
  logic [63:0] core_d_resp_rdata;
  logic core_d_resp_error;

  logic i_ram_sel;
  logic i_rom_sel;
  logic d_ram_sel;
  logic d_uart_sel;
  logic d_fin_sel;
  logic d_clint_sel;
  logic d_plic_sel;

  logic mem_i_resp_valid;
  logic [63:0] mem_i_resp_rdata;
  logic mem_i_resp_error;
  logic mem_d_resp_valid;
  logic [63:0] mem_d_resp_rdata;
  logic mem_d_resp_error;

  logic rom_resp_valid;
  logic [63:0] rom_resp_rdata;
  logic rom_resp_error;

  logic uart_resp_valid;
  logic [63:0] uart_resp_rdata;
  logic uart_resp_error;
  logic uart_irq;
  logic fin_resp_valid;
  logic [63:0] fin_resp_rdata;
  logic fin_resp_error;

  logic clint_resp_valid;
  logic [63:0] clint_resp_rdata;
  logic clint_resp_error;
  logic clint_mtip;
  logic clint_msip;
  logic [63:0] clint_mtime;

  logic plic_resp_valid;
  logic [63:0] plic_resp_rdata;
  logic plic_resp_error;
  logic plic_meip;
  logic plic_seip;
  logic [31:0] plic_sources;

  assign i_ram_sel = (core_i_req_addr >= RAM_BASE) &&
                     (core_i_req_addr < M3_RAM_END);
  assign i_rom_sel = (core_i_req_addr >= BOOT_ROM_BASE) &&
                     (core_i_req_addr < BOOT_ROM_END);

  assign d_ram_sel = (core_d_req_addr >= RAM_BASE) &&
                     (core_d_req_addr < M3_RAM_END);
  assign d_uart_sel = (core_d_req_addr >= UART_BASE) &&
                      (core_d_req_addr <= (UART_BASE + 64'h7));
  assign d_fin_sel = (core_d_req_addr >= FINISHER_BASE) &&
                     (core_d_req_addr <= (FINISHER_BASE + 64'h3));
  assign d_clint_sel = (core_d_req_addr >= CLINT_BASE) &&
                       (core_d_req_addr < CLINT_END);
  assign d_plic_sel = (core_d_req_addr >= PLIC_BASE) &&
                      (core_d_req_addr < PLIC_END);

  always_comb begin
    core_i_resp_valid = 1'b0;
    core_i_resp_rdata = 64'h0;
    core_i_resp_error = core_i_req_valid;
    if (i_ram_sel) begin
      core_i_resp_valid = mem_i_resp_valid;
      core_i_resp_rdata = mem_i_resp_rdata;
      core_i_resp_error = mem_i_resp_error;
    end else if (i_rom_sel) begin
      core_i_resp_valid = rom_resp_valid;
      core_i_resp_rdata = rom_resp_rdata;
      core_i_resp_error = rom_resp_error;
    end
  end

  always_comb begin
    core_d_resp_valid = 1'b0;
    core_d_resp_rdata = 64'h0;
    core_d_resp_error = core_d_req_valid;
    if (d_ram_sel) begin
      core_d_resp_valid = mem_d_resp_valid;
      core_d_resp_rdata = mem_d_resp_rdata;
      core_d_resp_error = mem_d_resp_error;
    end else if (d_uart_sel) begin
      core_d_resp_valid = uart_resp_valid;
      core_d_resp_rdata = uart_resp_rdata;
      core_d_resp_error = uart_resp_error;
    end else if (d_fin_sel) begin
      core_d_resp_valid = fin_resp_valid;
      core_d_resp_rdata = fin_resp_rdata;
      core_d_resp_error = fin_resp_error;
    end else if (d_clint_sel) begin
      core_d_resp_valid = clint_resp_valid;
      core_d_resp_rdata = clint_resp_rdata;
      core_d_resp_error = clint_resp_error;
    end else if (d_plic_sel) begin
      core_d_resp_valid = plic_resp_valid;
      core_d_resp_rdata = plic_resp_rdata;
      core_d_resp_error = plic_resp_error;
    end
  end

  logic core_d_req_atomic;
  logic [1:0] core_d_atomic_size;
  logic [4:0] core_d_atomic_op;
  logic [63:0] core_d_atomic_rdata;
  logic [63:0] core_ptw_i_addr0, core_ptw_i_addr1, core_ptw_i_addr2;
  logic [63:0] core_ptw_i_rdata0, core_ptw_i_rdata1, core_ptw_i_rdata2;
  logic core_ptw_i_we;
  logic [63:0] core_ptw_i_waddr, core_ptw_i_wdata;
  logic [63:0] core_ptw_d_addr0, core_ptw_d_addr1, core_ptw_d_addr2;
  logic [63:0] core_ptw_d_rdata0, core_ptw_d_rdata1, core_ptw_d_rdata2;
  logic core_ptw_d_we;
  logic [63:0] core_ptw_d_waddr, core_ptw_d_wdata;

  core_m5 u_core (
    .clk_i(clk_i),
    .rst_ni(rst_ni),
    .i_req_valid_o(core_i_req_valid),
    .i_req_addr_o(core_i_req_addr),
    .i_resp_valid_i(core_i_resp_valid),
    .i_resp_rdata_i(core_i_resp_rdata),
    .i_resp_error_i(core_i_resp_error),
    .d_req_valid_o(core_d_req_valid),
    .d_req_write_o(core_d_req_write),
    .d_req_addr_o(core_d_req_addr),
    .d_req_wdata_o(core_d_req_wdata),
    .d_req_wstrb_o(core_d_req_wstrb),
    .d_resp_valid_i(core_d_resp_valid),
    .d_resp_rdata_i(core_d_resp_rdata),
    .d_resp_error_i(core_d_resp_error),
    .d_req_atomic_o(core_d_req_atomic),
    .d_atomic_size_o(core_d_atomic_size),
    .d_atomic_op_o(core_d_atomic_op),
    .d_atomic_rdata_i(core_d_atomic_rdata),
    .ptw_i_addr0_o(core_ptw_i_addr0),
    .ptw_i_addr1_o(core_ptw_i_addr1),
    .ptw_i_addr2_o(core_ptw_i_addr2),
    .ptw_i_rdata0_i(core_ptw_i_rdata0),
    .ptw_i_rdata1_i(core_ptw_i_rdata1),
    .ptw_i_rdata2_i(core_ptw_i_rdata2),
    .ptw_i_we_o(core_ptw_i_we),
    .ptw_i_waddr_o(core_ptw_i_waddr),
    .ptw_i_wdata_o(core_ptw_i_wdata),
    .ptw_d_addr0_o(core_ptw_d_addr0),
    .ptw_d_addr1_o(core_ptw_d_addr1),
    .ptw_d_addr2_o(core_ptw_d_addr2),
    .ptw_d_rdata0_i(core_ptw_d_rdata0),
    .ptw_d_rdata1_i(core_ptw_d_rdata1),
    .ptw_d_rdata2_i(core_ptw_d_rdata2),
    .ptw_d_we_o(core_ptw_d_we),
    .ptw_d_waddr_o(core_ptw_d_waddr),
    .ptw_d_wdata_o(core_ptw_d_wdata),
    .mtip_i(clint_mtip),
    .msip_i(clint_msip),
    .meip_i(plic_meip),
    .seip_i(plic_seip),
    .mtime_i(clint_mtime),
    .trace_valid_o(trace_valid_o),
    .trace_pc_o(trace_pc_o),
    .trace_instr_o(trace_instr_o),
    .trace_rd_o(trace_rd_o),
    .trace_wdata_o(trace_wdata_o),
    .trace_mem_we_o(trace_mem_we_o),
    .trace_mem_re_o(trace_mem_re_o),
    .trace_mem_addr_o(trace_mem_addr_o),
    .trace_mem_wdata_o(trace_mem_wdata_o),
    .trace_mem_rdata_o(trace_mem_rdata_o),
    .trace_exception_o(trace_exception_o),
    .trace_priv_o(trace_priv_o),

    .trace2_valid_o(trace2_valid_o),
    .trace2_pc_o(trace2_pc_o),
    .trace2_instr_o(trace2_instr_o),
    .trace2_rd_o(trace2_rd_o),
    .trace2_wdata_o(trace2_wdata_o),
    .trace2_mem_we_o(trace2_mem_we_o),
    .trace2_mem_re_o(trace2_mem_re_o),
    .trace2_mem_addr_o(trace2_mem_addr_o),
    .trace2_mem_wdata_o(trace2_mem_wdata_o),
    .trace2_mem_rdata_o(trace2_mem_rdata_o),
    .trace2_exception_o(trace2_exception_o),
    .trace2_priv_o(trace2_priv_o),

    .perf_cycles_o(perf_cycles_o),
    .perf_commits_o(perf_commits_o),
    .perf_redirects_o(perf_redirects_o),
    .perf_recovery_cycles_o(perf_recovery_cycles_o),
    .perf_undo_entries_o(perf_undo_entries_o),
    .perf_iq_full_o(perf_iq_full_o),
    .perf_lsu_full_o(perf_lsu_full_o),
    .perf_sq_full_o(perf_sq_full_o),
    .perf_branches_o(perf_branches_o),
    .perf_mispredicts_o(perf_mispredicts_o)
  );

  mem_model_dual #(
    .DEPTH_BYTES(M3_RAM_BYTES)
  ) u_ram (
    .clk_i(clk_i),
    .load_valid_i(load_valid_i),
    .load_addr_i(load_addr_i),
    .load_wdata_i(load_wdata_i),
    .load_wstrb_i(load_wstrb_i),
    .i_req_valid_i(core_i_req_valid && i_ram_sel),
    .i_req_addr_i(core_i_req_addr),
    .i_resp_valid_o(mem_i_resp_valid),
    .i_resp_rdata_o(mem_i_resp_rdata),
    .i_resp_error_o(mem_i_resp_error),
    .d_req_valid_i(core_d_req_valid && d_ram_sel),
    .d_req_write_i(core_d_req_write),
    .d_req_addr_i(core_d_req_addr),
    .d_req_wdata_i(core_d_req_wdata),
    .d_req_wstrb_i(core_d_req_wstrb),
    .d_resp_valid_o(mem_d_resp_valid),
    .d_resp_rdata_o(mem_d_resp_rdata),
        .d_resp_error_o(mem_d_resp_error),
    .ptw_i_addr0_i(core_ptw_i_addr0),
    .ptw_i_addr1_i(core_ptw_i_addr1),
    .ptw_i_addr2_i(core_ptw_i_addr2),
    .ptw_i_rdata0_o(core_ptw_i_rdata0),
    .ptw_i_rdata1_o(core_ptw_i_rdata1),
    .ptw_i_rdata2_o(core_ptw_i_rdata2),
    .ptw_i_we_i(core_ptw_i_we),
    .ptw_i_waddr_i(core_ptw_i_waddr),
    .ptw_i_wdata_i(core_ptw_i_wdata),
    .ptw_d_addr0_i(core_ptw_d_addr0),
    .ptw_d_addr1_i(core_ptw_d_addr1),
    .ptw_d_addr2_i(core_ptw_d_addr2),
    .ptw_d_rdata0_o(core_ptw_d_rdata0),
    .ptw_d_rdata1_o(core_ptw_d_rdata1),
    .ptw_d_rdata2_o(core_ptw_d_rdata2),
    .ptw_d_we_i(core_ptw_d_we),
    .ptw_d_waddr_i(core_ptw_d_waddr),
    .ptw_d_wdata_i(core_ptw_d_wdata),
    .amo_valid_i(core_d_req_atomic),
    .amo_size_i(core_d_atomic_size),
    .amo_op_i(core_d_atomic_op),
    .amo_addr_i(core_d_req_addr),
    .amo_src_i(core_d_req_wdata),
    .amo_old_o(core_d_atomic_rdata)
  );

  boot_rom u_rom (
    .req_valid_i(core_i_req_valid && i_rom_sel),
    .req_addr_i(core_i_req_addr),
    .resp_valid_o(rom_resp_valid),
    .resp_rdata_o(rom_resp_rdata),
    .resp_error_o(rom_resp_error)
  );

  uart_model u_uart (
    .clk_i(clk_i),
    .rst_ni(rst_ni),
    .req_valid_i(core_d_req_valid && d_uart_sel),
    .req_write_i(core_d_req_write),
    .req_addr_i(core_d_req_addr),
    .req_wdata_i(core_d_req_wdata[7:0]),
    .req_wstrb_i(core_d_req_wstrb[0]),
    .resp_valid_o(uart_resp_valid),
    .resp_rdata_o(uart_resp_rdata),
    .resp_error_o(uart_resp_error),
    .rx_valid_i(uart_rx_valid_i),
    .rx_data_i(uart_rx_data_i),
    .irq_o(uart_irq),
    .tx_valid_o(uart_tx_valid_o),
    .tx_data_o(uart_tx_data_o)
  );

  finisher_model u_fin (
    .clk_i(clk_i),
    .rst_ni(rst_ni),
    .req_valid_i(core_d_req_valid && d_fin_sel),
    .req_write_i(core_d_req_write),
    .req_addr_i(core_d_req_addr),
    .req_wdata_i(core_d_req_wdata[31:0]),
    .req_wstrb_i(core_d_req_wstrb[3:0]),
    .resp_valid_o(fin_resp_valid),
    .resp_rdata_o(fin_resp_rdata),
    .resp_error_o(fin_resp_error),
    .pass_o(finisher_pass_o),
    .fail_o(finisher_fail_o)
  );

  clint_model u_clint (
    .clk_i(clk_i),
    .rst_ni(rst_ni),
    .req_valid_i(core_d_req_valid && d_clint_sel),
    .req_write_i(core_d_req_write),
    .req_addr_i(core_d_req_addr),
    .req_wdata_i(core_d_req_wdata),
    .req_wstrb_i(core_d_req_wstrb),
    .resp_valid_o(clint_resp_valid),
    .resp_rdata_o(clint_resp_rdata),
    .resp_error_o(clint_resp_error),
    .mtip_o(clint_mtip),
    .msip_o(clint_msip),
    .mtime_o(clint_mtime)
  );

  assign plic_sources = uart_irq ? 32'h0000_0400 : 32'h0;
  plic_model u_plic (
    .clk_i(clk_i),
    .rst_ni(rst_ni),
    .req_valid_i(core_d_req_valid && d_plic_sel),
    .req_write_i(core_d_req_write),
    .req_addr_i(core_d_req_addr),
    .req_wdata_i(core_d_req_wdata),
    .req_wstrb_i(core_d_req_wstrb),
    .resp_valid_o(plic_resp_valid),
    .resp_rdata_o(plic_resp_rdata),
    .resp_error_o(plic_resp_error),
    .src_irq_i(plic_sources),
    .meip_o(plic_meip),
    .seip_o(plic_seip)
  );

endmodule
