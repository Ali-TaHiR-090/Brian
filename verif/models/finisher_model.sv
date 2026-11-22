// M0 test finisher model. Not synthesizable RTL; it is a simulation model.
// A 32-bit write of FINISHER_PASS sets pass_o; any other write clears it.
// Reads return zero. The testbench terminates on pass_o/fail_o or a timeout.
module finisher_model (
  input logic clk_i,
  input logic rst_ni,

  input logic req_valid_i,
  input logic req_write_i,
  input logic [63:0] req_addr_i,
  input logic [31:0] req_wdata_i,
  input logic [3:0] req_wstrb_i,

  output logic resp_valid_o,
  output logic [63:0] resp_rdata_o,
  output logic resp_error_o,

  output logic pass_o,
  output logic fail_o
);

  import core_pkg::*;

  logic hit;
  assign hit = (req_addr_i >= FINISHER_BASE) &&
               (req_addr_i <= (FINISHER_BASE + 64'h3));

  always_ff @(posedge clk_i) begin
    if (!rst_ni) begin
      resp_valid_o <= 1'b0;
      resp_rdata_o <= 64'h0;
      resp_error_o <= 1'b0;
      pass_o <= 1'b0;
      fail_o <= 1'b0;
    end else begin
      resp_valid_o <= req_valid_i;
      resp_rdata_o <= 64'h0;
      resp_error_o <= req_valid_i && !hit;

      if (req_valid_i && req_write_i && hit && (|req_wstrb_i)) begin
        pass_o <= (req_wdata_i == FINISHER_PASS);
        fail_o <= (req_wdata_i == FINISHER_FAIL);
      end
    end
  end

endmodule
