// M0 16550-lite model. Not synthesizable RTL; it is a simulation model.
// THR writes emit one byte on tx_valid_o for the testbench transcript.
// Only the registers needed by the M0 smoke test are implemented.
module uart_model (
  input logic clk_i,
  input logic rst_ni,

  input logic req_valid_i,
  input logic req_write_i,
  input logic [63:0] req_addr_i,
  input logic [7:0] req_wdata_i,
  input logic req_wstrb_i,

  output logic resp_valid_o,
  output logic [63:0] resp_rdata_o,
  output logic resp_error_o,

  output logic tx_valid_o,
  output logic [7:0] tx_data_o
);

  import core_pkg::*;

  logic hit;
  logic [2:0] reg_off;

  logic [7:0] ier_q;
  logic [7:0] lcr_q;
  logic [7:0] mcr_q;
  logic [7:0] scr_q;

  localparam logic [7:0] LSR_VALUE = UART_LSR_THRE | UART_LSR_TEMT;

  assign reg_off = req_addr_i[2:0];
  assign hit = (req_addr_i >= UART_BASE) && (req_addr_i <= (UART_BASE + 64'h7));

  always_ff @(posedge clk_i) begin
    if (!rst_ni) begin
      resp_valid_o <= 1'b0;
      resp_rdata_o <= 64'h0;
      resp_error_o <= 1'b0;
      tx_valid_o <= 1'b0;
      tx_data_o <= 8'h0;
      ier_q <= 8'h0;
      lcr_q <= 8'h0;
      mcr_q <= 8'h0;
      scr_q <= 8'h0;
    end else begin
      resp_valid_o <= req_valid_i;
      resp_error_o <= req_valid_i && !hit;
      resp_rdata_o <= 64'h0;
      tx_valid_o <= 1'b0;

      if (req_valid_i && req_write_i && hit && req_wstrb_i) begin
        case (reg_off)
          UART_RBR_THR_DLL: begin
            tx_valid_o <= 1'b1;
            tx_data_o <= req_wdata_i;
          end
          UART_IER_DLM: ier_q <= req_wdata_i[7:0];
          UART_LCR: lcr_q <= req_wdata_i[7:0];
          UART_MCR: mcr_q <= req_wdata_i[7:0];
          UART_SCR: scr_q <= req_wdata_i[7:0];
          default: begin
          end
        endcase
      end

      if (req_valid_i && !req_write_i && hit) begin
        case (reg_off)
          UART_RBR_THR_DLL: resp_rdata_o <= 64'h0;
          UART_IER_DLM: resp_rdata_o <= {56'h0, ier_q};
          UART_IIR_FCR: resp_rdata_o <= 64'h0;
          UART_LCR: resp_rdata_o <= {56'h0, lcr_q};
          UART_MCR: resp_rdata_o <= {56'h0, mcr_q};
          UART_LSR: resp_rdata_o <= {56'h0, LSR_VALUE};
          UART_MSR: resp_rdata_o <= 64'h0;
          UART_SCR: resp_rdata_o <= {56'h0, scr_q};
          default: resp_rdata_o <= 64'h0;
        endcase
      end
    end
  end

endmodule
