// M3 fetch: virtual PC, translated physical block, 8-byte block into an
// 8-instruction FIB. The MMU supplies the physical address and fault signal.
module fetch_unit_m3 (
  input logic clk_i,
  input logic rst_ni,

  input logic flush_i,
  input logic [63:0] flush_pc_i,

  input logic [63:0] fetch_phys_addr_i,
  input logic fetch_fault_i,
  output logic i_req_valid_o,
  output logic [63:0] i_req_addr_o,
  input logic i_resp_valid_i,
  input logic [63:0] i_resp_rdata_i,
  input logic i_resp_error_i,

  output logic fib_valid_o,
  output logic [31:0] fib_instr_o,
  output logic [63:0] fib_pc_o,
  input logic fib_pop_i,
  output logic [63:0] fetch_pc_o,
  output logic [63:0] fetch_block_vaddr_o,
  output logic fetch_fault_o,
  output logic [63:0] fetch_fault_pc_o
);

  import core_pkg::*;

  localparam int unsigned FIB_DEPTH = 8;

  logic [63:0] fetch_pc_q;
  logic [63:0] block_addr;
  logic [31:0] fib_instr_q [0:FIB_DEPTH-1];
  logic [63:0] fib_pc_q [0:FIB_DEPTH-1];
  logic [2:0] head_q;
  logic [2:0] tail_q;
  logic [3:0] count_q;

  logic [63:0] push_pc0;
  logic [31:0] push_instr0;
  logic [63:0] push_pc1;
  logic [31:0] push_instr1;
  logic push_two;
  logic [3:0] push_count;
  logic accept_fetch;
  logic pop;
  logic [3:0] next_count;

  assign block_addr = fetch_pc_q & ~64'h7;

  // A redirect to a 4-mod-8 PC can only use the upper instruction of the
  // aligned block. The next fetch starts at the following aligned block.
  assign push_two = !fetch_pc_q[2];
  assign push_pc0 = fetch_pc_q[2] ? (block_addr + 64'h4) : block_addr;
  assign push_instr0 = fetch_pc_q[2] ? i_resp_rdata_i[63:32] : i_resp_rdata_i[31:0];
  assign push_pc1 = block_addr + 64'h4;
  assign push_instr1 = i_resp_rdata_i[63:32];
  assign push_count = push_two ? 4'd2 : 4'd1;

  assign accept_fetch = i_resp_valid_i && !i_resp_error_i && !flush_i &&
                        !fetch_fault_i && ((count_q + push_count) <= 4'd8);
  assign pop = fib_pop_i && (count_q != 4'd0);
  assign next_count = count_q + (accept_fetch ? push_count : 4'd0) -
                      (pop ? 4'd1 : 4'd0);

  assign i_req_valid_o = !flush_i && (count_q <= 4'd6);
  assign i_req_addr_o = fetch_phys_addr_i;

  assign fib_valid_o = (count_q != 4'd0);
  assign fib_instr_o = fib_instr_q[head_q];
  assign fib_pc_o = fib_pc_q[head_q];
  assign fetch_pc_o = fetch_pc_q;
  assign fetch_block_vaddr_o = block_addr;
  assign fetch_fault_o = i_req_valid_o && i_resp_error_i;
  assign fetch_fault_pc_o = fetch_pc_q;

  always_ff @(posedge clk_i) begin
    if (!rst_ni) begin
      fetch_pc_q <= 64'h0000_0000_0000_1000;
      head_q <= 3'd0;
      tail_q <= 3'd0;
      count_q <= 4'd0;
    end else begin
      if (flush_i) begin
        fetch_pc_q <= flush_pc_i;
        head_q <= 3'd0;
        tail_q <= 3'd0;
        count_q <= 4'd0;
      end else begin
        if (accept_fetch) begin
          fib_instr_q[tail_q] <= push_instr0;
          fib_pc_q[tail_q] <= push_pc0;
          if (push_two) begin
            fib_instr_q[tail_q + 3'd1] <= push_instr1;
            fib_pc_q[tail_q + 3'd1] <= push_pc1;
          end
          tail_q <= tail_q + (push_two ? 3'd2 : 3'd1);
          fetch_pc_q <= block_addr + 64'h8;
        end
        if (pop) begin
          head_q <= head_q + 3'd1;
        end
        count_q <= next_count;
      end
    end
  end

endmodule
