// M0 behavioral RAM model. Not synthesizable RTL; it is a simulation model.
// A request receives a response one cycle later. Reads return 8 bytes; writes
// apply an 8-bit byte mask. Out-of-range accesses return an error response.
module mem_model #(
  parameter int unsigned DEPTH_BYTES = 4096
) (
  input logic clk_i,
  input logic rst_ni,

  input logic req_valid_i,
  input logic req_write_i,
  input logic [63:0] req_addr_i,
  input logic [63:0] req_wdata_i,
  input logic [7:0] req_wstrb_i,

  output logic resp_valid_o,
  output logic [63:0] resp_rdata_o,
  output logic resp_error_o
);

  import core_pkg::*;

  localparam int unsigned ADDR_BITS = $clog2(DEPTH_BYTES);
  localparam logic [63:0] LAST_OFFSET = 64'(DEPTH_BYTES - 8);

  logic [7:0] mem_q [0:DEPTH_BYTES-1];
  logic [63:0] off;
  logic [ADDR_BITS-1:0] idx;
  logic hit;

  assign off = req_addr_i - RAM_BASE;
  assign idx = off[ADDR_BITS-1:0];
  assign hit = (req_addr_i >= RAM_BASE) && (off <= LAST_OFFSET);

  always_ff @(posedge clk_i) begin
    if (!rst_ni) begin
      resp_valid_o <= 1'b0;
      resp_rdata_o <= 64'h0;
      resp_error_o <= 1'b0;
    end else begin
      resp_valid_o <= req_valid_i;
      resp_error_o <= req_valid_i && !hit;
      if (req_valid_i && hit && req_write_i) begin
        for (int unsigned i = 0; i < 8; i++) begin
          if (req_wstrb_i[i]) begin
            mem_q[idx + ADDR_BITS'(i)] <= req_wdata_i[8*i +: 8];
          end
        end
      end
      if (req_valid_i && hit && !req_write_i) begin
        for (int unsigned i = 0; i < 8; i++) begin
          resp_rdata_o[8*i +: 8] <= mem_q[idx + ADDR_BITS'(i)];
        end
      end
    end
  end

endmodule
