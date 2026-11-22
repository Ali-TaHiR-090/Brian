// M0 non-pipeline smoke controller. It is not a CPU and must never become one.
// It exercises the behavioral RAM, UART, and finisher models with a few
// ordered bus transactions, then requests a successful finisher write.
module toy_controller (
  input logic clk_i,
  input logic rst_ni,

  output logic req_valid_o,
  output logic req_write_o,
  output logic [63:0] req_addr_o,
  output logic [63:0] req_wdata_o,
  output logic [7:0] req_wstrb_o,

  input logic resp_valid_i,
  input logic [63:0] resp_rdata_i,
  input logic resp_error_i,

  output logic done_o,
  output logic pass_o
);

  import core_pkg::*;

  localparam logic [4:0] ST_MEM_WR_REQ  = 5'd0;
  localparam logic [4:0] ST_MEM_WR_WAIT = 5'd1;
  localparam logic [4:0] ST_MEM_RD_REQ  = 5'd2;
  localparam logic [4:0] ST_MEM_RD_WAIT = 5'd3;
  localparam logic [4:0] ST_BYTE_WR_REQ = 5'd4;
  localparam logic [4:0] ST_BYTE_WR_WAIT= 5'd5;
  localparam logic [4:0] ST_BYTE_RD_REQ = 5'd6;
  localparam logic [4:0] ST_BYTE_RD_WAIT= 5'd7;
  localparam logic [4:0] ST_UART_REQ    = 5'd8;
  localparam logic [4:0] ST_UART_WAIT   = 5'd9;
  localparam logic [4:0] ST_FIN_REQ     = 5'd10;
  localparam logic [4:0] ST_FIN_WAIT    = 5'd11;
  localparam logic [4:0] ST_DONE        = 5'd12;

  localparam logic [63:0] PATTERN = 64'h1122_3344_5566_7788;
  localparam logic [7:0] BYTE_VALUE = 8'h5A;

  logic [4:0] state_q;
  logic [3:0] uart_idx_q;
  logic ok_q;
  logic done_q;

  assign done_o = done_q;
  assign pass_o = ok_q;

  function automatic logic [7:0] msg_char(input logic [3:0] idx);
    case (idx)
      4'd0: msg_char = "M";
      4'd1: msg_char = "0";
      4'd2: msg_char = " ";
      4'd3: msg_char = "h";
      4'd4: msg_char = "e";
      4'd5: msg_char = "l";
      4'd6: msg_char = "l";
      4'd7: msg_char = "o";
      4'd8: msg_char = "\n";
      default: msg_char = 8'h00;
    endcase
  endfunction

  always_ff @(posedge clk_i) begin
    if (!rst_ni) begin
      state_q <= ST_MEM_WR_REQ;
      uart_idx_q <= 4'd0;
      ok_q <= 1'b1;
      done_q <= 1'b0;
      req_valid_o <= 1'b0;
      req_write_o <= 1'b0;
      req_addr_o <= 64'h0;
      req_wdata_o <= 64'h0;
      req_wstrb_o <= 8'h0;
    end else begin
      req_valid_o <= 1'b0;
      req_write_o <= 1'b0;
      // Keep the address stable through the response cycle so the top-level
      // response mux can select the model that produced the response.
      req_wdata_o <= 64'h0;
      req_wstrb_o <= 8'h0;

      case (state_q)
        ST_MEM_WR_REQ: begin
          req_valid_o <= 1'b1;
          req_write_o <= 1'b1;
          req_addr_o <= RAM_BASE;
          req_wdata_o <= PATTERN;
          req_wstrb_o <= 8'hFF;
          state_q <= ST_MEM_WR_WAIT;
        end
        ST_MEM_WR_WAIT: begin
          if (resp_valid_i) begin
            if (resp_error_i) ok_q <= 1'b0;
            state_q <= ST_MEM_RD_REQ;
          end
        end
        ST_MEM_RD_REQ: begin
          req_valid_o <= 1'b1;
          req_addr_o <= RAM_BASE;
          state_q <= ST_MEM_RD_WAIT;
        end
        ST_MEM_RD_WAIT: begin
          if (resp_valid_i) begin
            if (resp_error_i || (resp_rdata_i != PATTERN)) ok_q <= 1'b0;
            state_q <= ST_BYTE_WR_REQ;
          end
        end
        ST_BYTE_WR_REQ: begin
          req_valid_o <= 1'b1;
          req_write_o <= 1'b1;
          req_addr_o <= (RAM_BASE + 64'h8);
          req_wdata_o <= {56'h0, BYTE_VALUE};
          req_wstrb_o <= 8'h01;
          state_q <= ST_BYTE_WR_WAIT;
        end
        ST_BYTE_WR_WAIT: begin
          if (resp_valid_i) begin
            if (resp_error_i) ok_q <= 1'b0;
            state_q <= ST_BYTE_RD_REQ;
          end
        end
        ST_BYTE_RD_REQ: begin
          req_valid_o <= 1'b1;
          req_addr_o <= (RAM_BASE + 64'h8);
          state_q <= ST_BYTE_RD_WAIT;
        end
        ST_BYTE_RD_WAIT: begin
          if (resp_valid_i) begin
            if (resp_error_i || (resp_rdata_i[7:0] != BYTE_VALUE)) ok_q <= 1'b0;
            state_q <= ST_UART_REQ;
          end
        end
        ST_UART_REQ: begin
          if (uart_idx_q == 4'd9) begin
            state_q <= ST_FIN_REQ;
          end else begin
            req_valid_o <= 1'b1;
            req_write_o <= 1'b1;
            req_addr_o <= UART_BASE;
            req_wdata_o <= {56'h0, msg_char(uart_idx_q)};
            req_wstrb_o <= 8'h01;
            state_q <= ST_UART_WAIT;
          end
        end
        ST_UART_WAIT: begin
          if (resp_valid_i) begin
            if (resp_error_i) ok_q <= 1'b0;
            if (uart_idx_q == 4'd8) begin
              state_q <= ST_FIN_REQ;
            end else begin
              uart_idx_q <= uart_idx_q + 4'd1;
              state_q <= ST_UART_REQ;
            end
          end
        end
        ST_FIN_REQ: begin
          req_valid_o <= 1'b1;
          req_write_o <= 1'b1;
          req_addr_o <= FINISHER_BASE;
          req_wdata_o <= {32'h0, FINISHER_PASS};
          req_wstrb_o <= 8'h0F;
          state_q <= ST_FIN_WAIT;
        end
        ST_FIN_WAIT: begin
          if (resp_valid_i) begin
            if (resp_error_i) ok_q <= 1'b0;
            done_q <= 1'b1;
            state_q <= ST_DONE;
          end
        end
        ST_DONE: begin
          done_q <= 1'b1;
        end
        default: state_q <= ST_MEM_WR_REQ;
      endcase
    end
  end

endmodule
