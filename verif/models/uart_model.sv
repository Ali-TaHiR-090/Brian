// 16550-lite simulation model with one-byte RX and interrupt support.
// THR writes emit one byte on tx_valid_o. Reads are combinational; register
// side effects (RBR read, RX arrival) are synchronous. This is a platform
// model, not a timing-accurate UART.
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

  input logic rx_valid_i,
  input logic [7:0] rx_data_i,
  output logic irq_o,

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
  logic [7:0] rbr_q;
  logic rx_ready_q;
  logic overrun_q;
  logic tx_irq_q;
  logic [7:0] lsr_value;

  assign reg_off = req_addr_i[2:0];
  assign hit = (req_addr_i >= UART_BASE) && (req_addr_i <= (UART_BASE + 64'h7));
  assign resp_valid_o = req_valid_i && hit;
  assign resp_error_o = req_valid_i && !hit;

  assign lsr_value = {1'b0, UART_LSR_TEMT[6], UART_LSR_THRE[5], 3'b000,
                      overrun_q, rx_ready_q};
  assign irq_o = (rx_ready_q && ier_q[0]) || (tx_irq_q && ier_q[1]);

  always_comb begin
    resp_rdata_o = 64'h0;
    if (req_valid_i && !req_write_i && hit) begin
      case (reg_off)
        UART_RBR_THR_DLL: resp_rdata_o = {56'h0, rbr_q};
        UART_IER_DLM: resp_rdata_o = {56'h0, ier_q};
        UART_IIR_FCR: resp_rdata_o = {56'h0,
                                      (rx_ready_q && ier_q[0]) ? 8'h04 :
                                      ((tx_irq_q && ier_q[1]) ? 8'h02 : 8'h01)};
        UART_LCR: resp_rdata_o = {56'h0, lcr_q};
        UART_MCR: resp_rdata_o = {56'h0, mcr_q};
        UART_LSR: resp_rdata_o = {56'h0, lsr_value};
        UART_MSR: resp_rdata_o = 64'h0;
        UART_SCR: resp_rdata_o = {56'h0, scr_q};
        default: resp_rdata_o = 64'h0;
      endcase
    end
  end

  always_ff @(posedge clk_i) begin
    if (!rst_ni) begin
      tx_valid_o <= 1'b0;
      tx_data_o <= 8'h0;
      ier_q <= 8'h0;
      lcr_q <= 8'h0;
      mcr_q <= 8'h0;
      scr_q <= 8'h0;
      rbr_q <= 8'h0;
      rx_ready_q <= 1'b0;
      overrun_q <= 1'b0;
      tx_irq_q <= 1'b0;
    end else begin
      tx_valid_o <= 1'b0;

      if (rx_valid_i) begin
        if (!rx_ready_q) begin
          rbr_q <= rx_data_i;
          rx_ready_q <= 1'b1;
        end else begin
          overrun_q <= 1'b1;
        end
      end

      if (req_valid_i && req_write_i && hit && req_wstrb_i) begin
        case (reg_off)
          UART_RBR_THR_DLL: begin
            tx_valid_o <= 1'b1;
            tx_data_o <= req_wdata_i;
            tx_irq_q <= 1'b1;
          end
          UART_IER_DLM: begin
            ier_q <= req_wdata_i[7:0];
            tx_irq_q <= req_wdata_i[1];
          end
          UART_LCR: lcr_q <= req_wdata_i[7:0];
          UART_MCR: mcr_q <= req_wdata_i[7:0];
          UART_SCR: scr_q <= req_wdata_i[7:0];
          default: begin
          end
        endcase
      end

      if (req_valid_i && !req_write_i && hit) begin
        case (reg_off)
          UART_RBR_THR_DLL: begin
            rx_ready_q <= 1'b0;
            overrun_q <= 1'b0;
          end
          UART_IIR_FCR: begin
            tx_irq_q <= 1'b0;
          end
          default: begin
          end
        endcase
      end
    end
  end

endmodule
