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
  output logic d_resp_error_o,

  // Page-table walker ports (M3): three combinational reads and one A/D
  // write per instruction/data channel.
  input logic [63:0] ptw_i_addr0_i,
  input logic [63:0] ptw_i_addr1_i,
  input logic [63:0] ptw_i_addr2_i,
  output logic [63:0] ptw_i_rdata0_o,
  output logic [63:0] ptw_i_rdata1_o,
  output logic [63:0] ptw_i_rdata2_o,
  input logic ptw_i_we_i,
  input logic [63:0] ptw_i_waddr_i,
  input logic [63:0] ptw_i_wdata_i,
  input logic [63:0] ptw_d_addr0_i,
  input logic [63:0] ptw_d_addr1_i,
  input logic [63:0] ptw_d_addr2_i,
  output logic [63:0] ptw_d_rdata0_o,
  output logic [63:0] ptw_d_rdata1_o,
  output logic [63:0] ptw_d_rdata2_o,
  input logic ptw_d_we_i,
  input logic [63:0] ptw_d_waddr_i,
  input logic [63:0] ptw_d_wdata_i,

  // Serialized atomic read-modify-write port (M3).
  input logic amo_valid_i,
  input logic [1:0] amo_size_i,
  input logic [4:0] amo_op_i,
  input logic [63:0] amo_addr_i,
  input logic [63:0] amo_src_i,
  output logic [63:0] amo_old_o
);

  import core_pkg::*;

  localparam int unsigned ADDR_BITS = $clog2(DEPTH_BYTES);
  localparam logic [63:0] LAST_OFFSET = 64'(DEPTH_BYTES - 8);

  logic [7:0] mem_q [0:DEPTH_BYTES-1];

  logic [63:0] i_off;
  logic [63:0] d_off;
  logic [63:0] load_off;
  logic [63:0] ptw_i_off;
  logic [63:0] ptw_d_off;
  logic [63:0] amo_off;
  logic [63:0] amo_old;
  logic [63:0] amo_new;
  logic amo_hit;
  logic [ADDR_BITS-1:0] i_idx;
  logic [ADDR_BITS-1:0] d_idx;
  logic [ADDR_BITS-1:0] load_idx;
  logic i_hit;
  logic d_hit;
  logic load_hit;

  assign i_off = i_req_addr_i - RAM_BASE;
  assign d_off = d_req_addr_i - RAM_BASE;
  assign load_off = load_addr_i - RAM_BASE;
  assign ptw_i_off = ptw_i_waddr_i - RAM_BASE;
  assign ptw_d_off = ptw_d_waddr_i - RAM_BASE;
  assign amo_off = amo_addr_i - RAM_BASE;
  assign amo_hit = (amo_addr_i >= RAM_BASE) && (amo_off <= LAST_OFFSET);
  assign amo_old_o = amo_old;
  assign i_idx = i_off[ADDR_BITS-1:0];
  assign d_idx = d_off[ADDR_BITS-1:0];
  assign load_idx = load_off[ADDR_BITS-1:0];
  assign i_hit = (i_req_addr_i >= RAM_BASE) && (i_off <= LAST_OFFSET);
  assign d_hit = (d_req_addr_i >= RAM_BASE) && (d_off <= LAST_OFFSET);
  assign load_hit = (load_addr_i >= RAM_BASE) && (load_off <= LAST_OFFSET);

  function automatic logic [63:0] ptw_read(input logic [63:0] addr);
    logic [ADDR_BITS-1:0] idx;
    logic [63:0] off;
    logic [63:0] data;
    off = addr - RAM_BASE;
    idx = off[ADDR_BITS-1:0];
    data = 64'h0;
    if ((addr >= RAM_BASE) && (off <= LAST_OFFSET)) begin
      for (int unsigned j = 0; j < 8; j++) begin
        data[8*j +: 8] = mem_q[idx + ADDR_BITS'(j)];
      end
    end
    return data;
  endfunction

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

  always_comb begin
    amo_old = 64'h0;
    if (amo_hit) begin
      for (int unsigned j = 0; j < 8; j++) begin
        amo_old[8*j +: 8] = mem_q[amo_off[ADDR_BITS-1:0] + ADDR_BITS'(j)];
      end
    end
  end

  always_comb begin
    logic [63:0] old_x;
    logic [63:0] src_x;
    if (amo_size_i == 2'd2) begin
      old_x = {{32{amo_old[31]}}, amo_old[31:0]};
      src_x = {{32{amo_src_i[31]}}, amo_src_i[31:0]};
    end else begin
      old_x = amo_old;
      src_x = amo_src_i;
    end
    case (amo_op_i)
      5'b00000: amo_new = old_x + src_x;
      5'b00001: amo_new = src_x;
      5'b00100: amo_new = old_x ^ src_x;
      5'b01000: amo_new = old_x | src_x;
      5'b01100: amo_new = old_x & src_x;
      5'b10000: amo_new = ($signed(old_x) < $signed(src_x)) ? old_x : src_x;
      5'b10100: amo_new = ($signed(old_x) > $signed(src_x)) ? old_x : src_x;
      5'b11000: amo_new = (old_x < src_x) ? old_x : src_x;
      5'b11100: amo_new = (old_x > src_x) ? old_x : src_x;
      default:  amo_new = old_x;
    endcase
    if (amo_size_i == 2'd2) begin
      amo_new[63:32] = 32'h0;
    end
  end

  assign ptw_i_rdata0_o = ptw_read(ptw_i_addr0_i);
  assign ptw_i_rdata1_o = ptw_read(ptw_i_addr1_i);
  assign ptw_i_rdata2_o = ptw_read(ptw_i_addr2_i);
  assign ptw_d_rdata0_o = ptw_read(ptw_d_addr0_i);
  assign ptw_d_rdata1_o = ptw_read(ptw_d_addr1_i);
  assign ptw_d_rdata2_o = ptw_read(ptw_d_addr2_i);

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
    if (ptw_i_we_i && (ptw_i_waddr_i >= RAM_BASE) &&
        (ptw_i_off <= LAST_OFFSET)) begin
      for (int unsigned i = 0; i < 8; i++) begin
        mem_q[ptw_i_off[ADDR_BITS-1:0] + ADDR_BITS'(i)] <=
          ptw_i_wdata_i[8*i +: 8];
      end
    end
    if (ptw_d_we_i && (ptw_d_waddr_i >= RAM_BASE) &&
        (ptw_d_off <= LAST_OFFSET)) begin
      for (int unsigned i = 0; i < 8; i++) begin
        mem_q[ptw_d_off[ADDR_BITS-1:0] + ADDR_BITS'(i)] <=
          ptw_d_wdata_i[8*i +: 8];
      end
    end
    if (amo_valid_i && amo_hit) begin
      for (int unsigned i = 0; i < ((amo_size_i == 2'd2) ? 4 : 8); i++) begin
        mem_q[amo_off[ADDR_BITS-1:0] + ADDR_BITS'(i)] <= amo_new[8*i +: 8];
      end
    end
  end

endmodule
