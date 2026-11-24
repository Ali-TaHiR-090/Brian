// M0 toy SoC top: no pipeline, no CPU. It connects the smoke controller to
// behavioral RAM, UART, and finisher models through a small address decode.
module toy_top (
  input logic clk_i,
  input logic rst_ni,

  output logic done_o,
  output logic pass_o,

  output logic uart_tx_valid_o,
  output logic [7:0] uart_tx_data_o,
  output logic uart_irq_o
);

  import core_pkg::*;

  localparam int unsigned TOY_MEM_BYTES = 4096;
  localparam logic [63:0] TOY_RAM_END = RAM_BASE + 64'h1000;

  logic ctrl_req_valid;
  logic ctrl_req_write;
  logic [63:0] ctrl_req_addr;
  logic [63:0] ctrl_req_wdata;
  logic [7:0] ctrl_req_wstrb;

  logic mem_sel;
  logic uart_sel;
  logic fin_sel;

  logic mem_resp_valid;
  logic [63:0] mem_resp_rdata;
  logic mem_resp_error;
  logic uart_resp_valid;
  logic [63:0] uart_resp_rdata;
  logic uart_resp_error;
  logic fin_resp_valid;
  logic [63:0] fin_resp_rdata;
  logic fin_resp_error;
  logic fin_pass;
  logic fin_fail;

  logic ctrl_resp_valid;
  logic [63:0] ctrl_resp_rdata;
  logic ctrl_resp_error;
  logic ctrl_done;
  logic ctrl_pass;

  assign mem_sel  = (ctrl_req_addr >= RAM_BASE) &&
                    (ctrl_req_addr < TOY_RAM_END);
  assign uart_sel = (ctrl_req_addr >= UART_BASE) &&
                    (ctrl_req_addr <= (UART_BASE + 64'h7));
  assign fin_sel  = (ctrl_req_addr >= FINISHER_BASE) &&
                    (ctrl_req_addr <= (FINISHER_BASE + 64'h3));

  always_comb begin
    ctrl_resp_rdata = 64'h0;
    if (mem_sel) begin
      ctrl_resp_rdata = mem_resp_rdata;
    end else if (uart_sel) begin
      ctrl_resp_rdata = uart_resp_rdata;
    end else if (fin_sel) begin
      ctrl_resp_rdata = fin_resp_rdata;
    end
  end

  assign ctrl_resp_valid = mem_resp_valid | uart_resp_valid | fin_resp_valid;
  assign ctrl_resp_error = mem_resp_error | uart_resp_error | fin_resp_error;

  mem_model #(
    .DEPTH_BYTES(TOY_MEM_BYTES)
  ) u_mem (
    .clk_i(clk_i),
    .rst_ni(rst_ni),
    .req_valid_i(ctrl_req_valid && mem_sel),
    .req_write_i(ctrl_req_write),
    .req_addr_i(ctrl_req_addr),
    .req_wdata_i(ctrl_req_wdata),
    .req_wstrb_i(ctrl_req_wstrb),
    .resp_valid_o(mem_resp_valid),
    .resp_rdata_o(mem_resp_rdata),
    .resp_error_o(mem_resp_error)
  );

  uart_model u_uart (
    .clk_i(clk_i),
    .rst_ni(rst_ni),
    .req_valid_i(ctrl_req_valid && uart_sel),
    .req_write_i(ctrl_req_write),
    .req_addr_i(ctrl_req_addr),
    .req_wdata_i(ctrl_req_wdata[7:0]),
    .req_wstrb_i(ctrl_req_wstrb[0]),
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
    .req_valid_i(ctrl_req_valid && fin_sel),
    .req_write_i(ctrl_req_write),
    .req_addr_i(ctrl_req_addr),
    .req_wdata_i(ctrl_req_wdata[31:0]),
    .req_wstrb_i(ctrl_req_wstrb[3:0]),
    .resp_valid_o(fin_resp_valid),
    .resp_rdata_o(fin_resp_rdata),
    .resp_error_o(fin_resp_error),
    .pass_o(fin_pass),
    .fail_o(fin_fail)
  );

  toy_controller u_ctrl (
    .clk_i(clk_i),
    .rst_ni(rst_ni),
    .req_valid_o(ctrl_req_valid),
    .req_write_o(ctrl_req_write),
    .req_addr_o(ctrl_req_addr),
    .req_wdata_o(ctrl_req_wdata),
    .req_wstrb_o(ctrl_req_wstrb),
    .resp_valid_i(ctrl_resp_valid),
    .resp_rdata_i(ctrl_resp_rdata),
    .resp_error_i(ctrl_resp_error),
    .done_o(ctrl_done),
    .pass_o(ctrl_pass)
  );

  assign done_o = ctrl_done;
  assign pass_o = ctrl_pass && fin_pass && !fin_fail;

endmodule
