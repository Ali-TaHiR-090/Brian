// M5 two-wide fetch unit: 8-byte I blocks, an 8-entry FIB, and a synthetic
// fetch-fault entry that stops younger fetch until commit redirects.
module fetch_unit_m5 (
  input logic clk_i,
  input logic rst_ni,

  input logic flush_i,
  input logic [63:0] flush_pc_i,

  input logic [63:0] fetch_phys_addr_i,
  input logic fetch_fault_i,
  input logic [3:0] fetch_fault_cause_i,

  output logic i_req_valid_o,
  output logic [63:0] i_req_addr_o,
  input logic i_resp_valid_i,
  input logic [63:0] i_resp_rdata_i,
  input logic i_resp_error_i,

  output logic [1:0] fib_valid_o,
  output logic [63:0] fib_pc0_o,
  output logic [63:0] fib_pc1_o,
  output logic [31:0] fib_instr0_o,
  output logic [31:0] fib_instr1_o,
  output logic [1:0] fib_fault_o,
  output logic [3:0] fib_cause0_o,
  output logic [3:0] fib_cause1_o,
  output logic [63:0] fib_tval0_o,
  output logic [63:0] fib_tval1_o,
  input logic [1:0] fib_pop_i,

  output logic [63:0] fetch_pc_o,
  output logic [63:0] fetch_block_vaddr_o
);

  import ooo_pkg::*;

  logic [63:0] fetch_pc_q;
  logic fault_latched_q;
  logic [31:0] fib_instr_q [0:FIB_DEPTH-1];
  logic [63:0] fib_pc_q [0:FIB_DEPTH-1];
  logic fib_fault_q [0:FIB_DEPTH-1];
  logic [3:0] fib_cause_q [0:FIB_DEPTH-1];
  logic [63:0] fib_tval_q [0:FIB_DEPTH-1];
  logic [2:0] head_q;
  logic [2:0] tail_q;
  logic [3:0] count_q;

  logic [63:0] block_addr;
  logic push_two;
  logic [63:0] push_pc0;
  logic [63:0] push_pc1;
    logic [1:0] push_count;
  logic [31:0] push_instr0;
  logic [1:0] pop_count;
  logic accept_normal;
  logic accept_fault;
  logic [1:0] accepted;
  logic fault_now;
  /* verilator lint_off UNUSEDSIGNAL */
  logic [4:0] next_count_calc;
  logic [3:0] next_tail_calc;
  logic [3:0] next_head_calc;
  /* verilator lint_on UNUSEDSIGNAL */
  logic [3:0] next_count;
  logic [2:0] next_tail;
  logic [2:0] next_head;

  assign block_addr = fetch_pc_q & ~64'h7;
  assign push_two = !fetch_pc_q[2];
  assign push_pc0 = fetch_pc_q[2] ? (block_addr + 64'h4) : block_addr;
  assign push_instr0 = fetch_pc_q[2] ? i_resp_rdata_i[63:32] :
                                        i_resp_rdata_i[31:0];
  assign push_pc1 = block_addr + 64'h4;
  assign push_count = push_two ? 2'd2 : 2'd1;
  assign pop_count = {1'b0, fib_pop_i[0]} + {1'b0, fib_pop_i[1]};

  assign i_req_valid_o = !flush_i && !fault_latched_q &&
                         (count_q <= 4'd6);
  assign i_req_addr_o = fetch_phys_addr_i;

  assign fault_now = fetch_fault_i ||
                     (i_req_valid_o && i_resp_error_i);
  assign accept_normal = i_resp_valid_i && !i_resp_error_i &&
                         !fetch_fault_i && !flush_i && !fault_latched_q &&
                         (({1'b0, count_q} + {3'b0, push_count}) <= 5'd8);
  assign accept_fault = !flush_i && !fault_latched_q && fault_now &&
                        (count_q < 4'd8);
  assign accepted = accept_normal ? push_count :
                    (accept_fault ? 2'd1 : 2'd0);

  assign fib_valid_o = {count_q >= 4'd2, count_q >= 4'd1};
  assign fib_pc0_o = fib_pc_q[head_q];
  assign fib_pc1_o = fib_pc_q[head_q + 3'd1];
  assign fib_instr0_o = fib_instr_q[head_q];
  assign fib_instr1_o = fib_instr_q[head_q + 3'd1];
  assign fib_fault_o = {fib_fault_q[head_q + 3'd1], fib_fault_q[head_q]};
  assign fib_cause0_o = fib_cause_q[head_q];
  assign fib_cause1_o = fib_cause_q[head_q + 3'd1];
  assign fib_tval0_o = fib_tval_q[head_q];
  assign fib_tval1_o = fib_tval_q[head_q + 3'd1];
  assign fetch_pc_o = fetch_pc_q;
  assign fetch_block_vaddr_o = block_addr;

  always_comb begin
    next_count_calc = {1'b0, count_q} + {3'b0, accepted} -
                      {3'b0, pop_count};
    next_count = next_count_calc[3:0];
    next_tail_calc = {1'b0, tail_q} + {2'b0, accepted};
    next_tail = next_tail_calc[2:0];
    next_head_calc = {1'b0, head_q} + {2'b0, pop_count};
    next_head = next_head_calc[2:0];
  end

  always_ff @(posedge clk_i) begin
    if (!rst_ni) begin
      fetch_pc_q <= 64'h0000_0000_0000_1000;
      fault_latched_q <= 1'b0;
      head_q <= 3'd0;
      tail_q <= 3'd0;
      count_q <= 4'd0;
    end else if (flush_i) begin
      fetch_pc_q <= flush_pc_i;
      fault_latched_q <= 1'b0;
      head_q <= 3'd0;
      tail_q <= 3'd0;
      count_q <= 4'd0;
    end else begin
      if (accept_normal) begin
        fib_instr_q[tail_q] <= push_instr0;
        fib_pc_q[tail_q] <= push_pc0;
        fib_fault_q[tail_q] <= 1'b0;
        fib_cause_q[tail_q] <= 4'h0;
        fib_tval_q[tail_q] <= 64'h0;
        if (push_two) begin
          fib_instr_q[tail_q + 3'd1] <= i_resp_rdata_i[63:32];
          fib_pc_q[tail_q + 3'd1] <= push_pc1;
          fib_fault_q[tail_q + 3'd1] <= 1'b0;
          fib_cause_q[tail_q + 3'd1] <= 4'h0;
          fib_tval_q[tail_q + 3'd1] <= 64'h0;
        end
        fetch_pc_q <= block_addr + 64'h8;
      end else if (accept_fault) begin
        fib_instr_q[tail_q] <= 32'h0;
        fib_pc_q[tail_q] <= fetch_pc_q;
        fib_fault_q[tail_q] <= 1'b1;
        fib_cause_q[tail_q] <= fetch_fault_i ? fetch_fault_cause_i : 4'd1;
        fib_tval_q[tail_q] <= fetch_pc_q;
        fault_latched_q <= 1'b1;
      end
      head_q <= next_head;
      tail_q <= next_tail;
      count_q <= next_count;
    end
  end

endmodule
