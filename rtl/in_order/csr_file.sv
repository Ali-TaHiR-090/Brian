// M1 minimal M-mode CSR storage. This is deliberately not a full privileged
// implementation: there are no traps or privilege checks yet. It stores the
// CSRs the bare-metal p-tests write, returns 0 for mhartid, and exposes a
// fixed misa. M2 replaces this with the architectural CSR/trap implementation.
module csr_file (
  input logic clk_i,
  input logic rst_ni,
  input logic [11:0] addr_i,
  input logic [2:0] op_i,
  input logic [63:0] src_i,
  input logic write_en_i,
  input logic trap_valid_i,
  input logic [63:0] trap_pc_i,
  input logic [3:0] trap_cause_i,
  input logic [63:0] trap_tval_i,
  output logic [63:0] mtvec_o,
  output logic [63:0] rdata_o
);

  localparam logic [11:0] CSR_MISA    = 12'h301;
  localparam logic [11:0] CSR_MHARTID = 12'hF14;
  localparam logic [63:0] MISA_VALUE  = 64'h8000_0000_0014_1101;

  logic [63:0] csr_q [0:4095];
  logic [63:0] old;
  logic [63:0] new_value;
  logic [11:0] addr;

  assign addr = addr_i;
  assign old = csr_q[addr];
  assign mtvec_o = csr_q[12'h305];
  assign rdata_o = (addr == CSR_MHARTID) ? 64'h0 :
                   (addr == CSR_MISA) ? MISA_VALUE : old;

  always_comb begin
    new_value = old;
    case (op_i)
      3'd1, 3'd5: new_value = src_i;
      3'd2, 3'd6: new_value = old | src_i;
      3'd3, 3'd7: new_value = old & ~src_i;
      default: new_value = old;
    endcase
  end

  always_ff @(posedge clk_i) begin
    if (!rst_ni) begin
      // No bulk CSR-array reset; tests write the CSRs they read.
    end else if (trap_valid_i) begin
      csr_q[12'h341] <= trap_pc_i;       // mepc
      csr_q[12'h342] <= {60'h0, trap_cause_i};  // mcause
      csr_q[12'h343] <= trap_tval_i;     // mtval
    end else if (write_en_i && (addr != CSR_MHARTID) && (addr != CSR_MISA)) begin
      csr_q[addr] <= new_value;
    end
  end

endmodule
