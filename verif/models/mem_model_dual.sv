// M1 behavioral RAM with independent I and D ports and a loader write port.
// Reads are combinational; writes are synchronous. This is a reference-core
// simulation model, not final memory timing or a synthesizable RAM.
module mem_model_dual #(
  parameter int unsigned DEPTH_BYTES = 262144
) (
  input logic clk_i,

  // Loader port (used by the testbench while the core is in reset).
  input logic load_valid_i,
  input logic [63:0] load_addr_i,
  input logic [63:0] load_wdata_i,
  input logic [7:0] load_wstrb_i,

  // Instruction port.
  input logic i_req_valid_i,
  input logic [63:0] i_req_addr_i,
  output logic i_resp_valid_o,
  output logic [63:0] i_resp_rdata_o,
  output logic i_resp_error_o,

  // Data port.
  input logic d_req_valid_i,
  input logic d_req_write_i,
  input logic [63:0] d_req_addr_i,
  input logic [63:0] d_req_wdata_i,
  input logic [7:0] d_req_wstrb_i,
  output logic d_resp_valid_o,
  output logic [63:0] d_resp_rdata_o,
  output logic d_resp_error_o
);

  import core_pkg::*;

  localparam int unsigned ADDR_BITS = $clog2(DEPTH_BYTES);
  localparam logic [63:0] LAST_OFFSET = 64'(DEPTH_BYTES - 8);

  logic [7:0] mem_q [0:DEPTH_BYTES-1];

  logic [63:0] i_off;
  logic [63:0] d_off;
  logic [63:0] load_off;
  logic [ADDR_BITS-1:0] i_idx;
  logic [ADDR_BITS-1:0] d_idx;
  logic [ADDR_BITS-1:0] load_idx;
  logic i_hit;
  logic d_hit;
  logic load_hit;

  assign i_off = i_req_addr_i - RAM_BASE;
  assign d_off = d_req_addr_i - RAM_BASE;
  assign load_off = load_addr_i - RAM_BASE;
  assign i_idx = i_off[ADDR_BITS-1:0];
  assign d_idx = d_off[ADDR_BITS-1:0];
  assign load_idx = load_off[ADDR_BITS-1:0];
  assign i_hit = (i_req_addr_i >= RAM_BASE) && (i_off <= LAST_OFFSET);
  assign d_hit = (d_req_addr_i >= RAM_BASE) && (d_off <= LAST_OFFSET);
  assign load_hit = (load_addr_i >= RAM_BASE) && (load_off <= LAST_OFFSET);

  assign i_resp_valid_o = i_req_valid_i && i_hit;
  assign i_resp_error_o = i_req_valid_i && !i_hit;
  assign d_resp_valid_o = d_req_valid_i && d_hit;
  assign d_resp_error_o = d_req_valid_i && !d_hit;

  always_comb begin
    i_resp_rdata_o = 64'h0;
    if (i_hit) begin
      for (int unsigned i = 0; i < 8; i++) begin
        i_resp_rdata_o[8*i +: 8] = mem_q[i_idx + ADDR_BITS'(i)];
      end
    end
  end

  always_comb begin
    d_resp_rdata_o = 64'h0;
    if (d_hit) begin
      for (int unsigned i = 0; i < 8; i++) begin
        d_resp_rdata_o[8*i +: 8] = mem_q[d_idx + ADDR_BITS'(i)];
      end
    end
  end

  always_ff @(posedge clk_i) begin
    if (load_valid_i && load_hit) begin
      for (int unsigned i = 0; i < 8; i++) begin
        if (load_wstrb_i[i]) begin
          mem_q[load_idx + ADDR_BITS'(i)] <= load_wdata_i[8*i +: 8];
        end
      end
    end
    if (d_req_valid_i && d_req_write_i && d_hit) begin
      for (int unsigned i = 0; i < 8; i++) begin
        if (d_req_wstrb_i[i]) begin
          mem_q[d_idx + ADDR_BITS'(i)] <= d_req_wdata_i[8*i +: 8];
        end
      end
    end
  end

endmodule
