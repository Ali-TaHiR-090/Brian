// M1 simulation SoC: in-order core + behavioral RAM, boot ROM, UART, finisher.
// This is a reference platform, not the final synthesizable SoC.
module m1_soc (
  input logic clk_i,
  input logic rst_ni,

  input logic load_valid_i,
  input logic [63:0] load_addr_i,
  input logic [63:0] load_wdata_i,
  input logic [7:0] load_wstrb_i,

  output logic uart_tx_valid_o,
  output logic [7:0] uart_tx_data_o,
  output logic uart_irq_o,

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
  output logic trace_exception_o
);

  import core_pkg::*;

  localparam logic [63:0] BOOT_ROM_BASE = 64'h0000_0000_0000_1000;
  localparam logic [63:0] BOOT_ROM_END  = 64'h0000_0000_0000_2000;
  localparam int unsigned M1_RAM_BYTES  = 262144;
  localparam logic [63:0] M1_RAM_END    = RAM_BASE + 64'h0004_0000;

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
  logic fin_resp_valid;
  logic [63:0] fin_resp_rdata;
  logic fin_resp_error;

  assign i_ram_sel = (core_i_req_addr >= RAM_BASE) &&
                     (core_i_req_addr < M1_RAM_END);
  assign i_rom_sel = (core_i_req_addr >= BOOT_ROM_BASE) &&
                     (core_i_req_addr < BOOT_ROM_END);

  assign d_ram_sel = (core_d_req_addr >= RAM_BASE) &&
                     (core_d_req_addr < M1_RAM_END);
  assign d_uart_sel = (core_d_req_addr >= UART_BASE) &&
                      (core_d_req_addr <= (UART_BASE + 64'h7));
  assign d_fin_sel = (core_d_req_addr >= FINISHER_BASE) &&
                     (core_d_req_addr <= (FINISHER_BASE + 64'h3));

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
    end
  end

  core_m1 u_core (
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
    .trace_exception_o(trace_exception_o)
  );

  /* verilator lint_off UNUSEDSIGNAL */
  logic [63:0] ptw_i_r0_unused;
  logic [63:0] ptw_i_r1_unused;
  logic [63:0] ptw_i_r2_unused;
  logic [63:0] ptw_d_r0_unused;
  logic [63:0] ptw_d_r1_unused;
  logic [63:0] ptw_d_r2_unused;
  logic [63:0] amo_old_unused;
  /* verilator lint_on UNUSEDSIGNAL */

  mem_model_dual #(
    .DEPTH_BYTES(M1_RAM_BYTES)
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
    .ptw_i_addr0_i(64'h0),
    .ptw_i_addr1_i(64'h0),
    .ptw_i_addr2_i(64'h0),
    .ptw_i_rdata0_o(ptw_i_r0_unused),
    .ptw_i_rdata1_o(ptw_i_r1_unused),
    .ptw_i_rdata2_o(ptw_i_r2_unused),
    .ptw_i_we_i(1'b0),
    .ptw_i_waddr_i(64'h0),
    .ptw_i_wdata_i(64'h0),
    .ptw_d_addr0_i(64'h0),
    .ptw_d_addr1_i(64'h0),
    .ptw_d_addr2_i(64'h0),
    .ptw_d_rdata0_o(ptw_d_r0_unused),
    .ptw_d_rdata1_o(ptw_d_r1_unused),
    .ptw_d_rdata2_o(ptw_d_r2_unused),
    .ptw_d_we_i(1'b0),
    .ptw_d_waddr_i(64'h0),
    .ptw_d_wdata_i(64'h0),
    .amo_valid_i(1'b0),
    .amo_size_i(2'd0),
    .amo_op_i(5'd0),
    .amo_addr_i(64'h0),
    .amo_src_i(64'h0),
    .amo_old_o(amo_old_unused)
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
    .rx_valid_i(1'b0),
    .rx_data_i(8'h0),
    .irq_o(uart_irq_o),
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

endmodule
