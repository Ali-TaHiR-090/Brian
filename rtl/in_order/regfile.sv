// 32 x 64 architectural register file. x0 is hardwired; writes to x0 are
// ignored. The array is intentionally not reset: software initializes what it
// uses, and x0 never reads the array.
module regfile (
  input logic clk_i,
  input logic rst_ni,
  input logic [4:0] rs1_i,
  input logic [4:0] rs2_i,
  output logic [63:0] rs1_o,
  output logic [63:0] rs2_o,
  input logic we_i,
  input logic [4:0] rd_i,
  input logic [63:0] wdata_i
);

  logic [63:0] regs_q [0:31];

  assign rs1_o = (rs1_i == 5'd0) ? 64'h0 : regs_q[rs1_i];
  assign rs2_o = (rs2_i == 5'd0) ? 64'h0 : regs_q[rs2_i];

  always_ff @(posedge clk_i) begin
    if (!rst_ni) begin
      // No array reset. A valid architectural write is required before read.
    end else if (we_i && (rd_i != 5'd0)) begin
      regs_q[rd_i] <= wdata_i;
    end
  end

endmodule
