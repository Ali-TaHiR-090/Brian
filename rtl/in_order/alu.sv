// RV64I integer ALU. The word-op path implements the *W instructions and
// sign-extends the 32-bit result. Branch comparisons use the same operands.
module alu (
  input logic [63:0] a_i,
  input logic [63:0] b_i,
  input alu_op_t op_i,
  input logic word_op_i,
  output logic [63:0] result_o,
  output logic zero_o,
  output logic lt_o,
  output logic ltu_o
);

  import core_pkg::*;

  logic [31:0] a32;
  logic [31:0] b32;
  logic [31:0] result32;

  assign a32 = a_i[31:0];
  assign b32 = b_i[31:0];
  assign zero_o = (a_i == b_i);
  assign lt_o = ($signed(a_i) < $signed(b_i));
  assign ltu_o = (a_i < b_i);

  always_comb begin
    result32 = 32'h0;
    case (op_i)
      ALU_ADD:  result32 = a32 + b32;
      ALU_SUB:  result32 = a32 - b32;
      ALU_AND:  result32 = a32 & b32;
      ALU_OR:   result32 = a32 | b32;
      ALU_XOR:  result32 = a32 ^ b32;
      ALU_SLL:  result32 = a32 << b32[4:0];
      ALU_SRL:  result32 = a32 >> b32[4:0];
      ALU_SRA:  result32 = $signed(a32) >>> b32[4:0];
      ALU_SLT:  result32 = ($signed(a32) < $signed(b32)) ? 32'd1 : 32'd0;
      ALU_SLTU: result32 = (a32 < b32) ? 32'd1 : 32'd0;
      default:  result32 = 32'h0;
    endcase
  end

  always_comb begin
    if (word_op_i) begin
      result_o = {{32{result32[31]}}, result32};
    end else begin
      case (op_i)
        ALU_ADD:  result_o = a_i + b_i;
        ALU_SUB:  result_o = a_i - b_i;
        ALU_AND:  result_o = a_i & b_i;
        ALU_OR:   result_o = a_i | b_i;
        ALU_XOR:  result_o = a_i ^ b_i;
        ALU_SLL:  result_o = a_i << b_i[5:0];
        ALU_SRL:  result_o = a_i >> b_i[5:0];
        ALU_SRA:  result_o = $signed(a_i) >>> b_i[5:0];
        ALU_SLT:  result_o = ($signed(a_i) < $signed(b_i)) ? 64'd1 : 64'd0;
        ALU_SLTU: result_o = (a_i < b_i) ? 64'd1 : 64'd0;
        default:  result_o = 64'h0;
      endcase
    end
  end

endmodule
