// RV64M integer multiply/divide unit for the in-order reference core.
// Combinational and one instruction at a time; this is a reference-core
// implementation, not a pipelined or timing-optimized MDU.
module mdu (
  input logic [63:0] a_i,
  input logic [63:0] b_i,
  input mdu_op_t op_i,
  output logic [63:0] result_o
);

  import core_pkg::*;

  logic signed [63:0] a_s;
  logic signed [63:0] b_s;
  /* verilator lint_off UNUSEDSIGNAL */
  logic signed [127:0] prod_ss;
  logic signed [127:0] prod_su;
  logic [127:0] prod_uu;
  /* verilator lint_on UNUSEDSIGNAL */
  logic signed [63:0] div_s;
  logic signed [63:0] rem_s;
  logic [63:0] div_u;
  logic [63:0] rem_u;
  logic signed [31:0] a_w;
  logic signed [31:0] b_w;
  logic signed [31:0] prod_w_lo;
  logic signed [31:0] divw_s;
  logic signed [31:0] remw_s;
  logic [31:0] divuw_u;
  logic [31:0] remuw_u;

  assign a_s = a_i;
  assign b_s = b_i;
  assign prod_ss = $signed(a_i) * $signed(b_i);
  assign prod_su = $signed(a_i) * $signed({64'h0, b_i});
  assign prod_uu = a_i * b_i;

  always_comb begin
    div_s = 64'sh0;
    rem_s = a_s;
    div_u = 64'h0;
    rem_u = a_i;
    if (b_i == 64'h0) begin
      div_s = -64'sh1;
      div_u = 64'hFFFF_FFFF_FFFF_FFFF;
    end else begin
      if ((a_s == 64'sh8000_0000_0000_0000) && (b_s == -64'sh1)) begin
        div_s = a_s;
        rem_s = 64'sh0;
      end else begin
        div_s = a_s / b_s;
        rem_s = a_s % b_s;
      end
      div_u = a_i / b_i;
      rem_u = a_i % b_i;
    end
  end

  assign a_w = a_i[31:0];
  assign b_w = b_i[31:0];
  assign prod_w_lo = a_w * b_w;

  always_comb begin
    divw_s = 32'sh0;
    remw_s = a_w;
    divuw_u = 32'h0;
    remuw_u = a_i[31:0];
    if (b_i[31:0] == 32'h0) begin
      divw_s = -32'sh1;
      divuw_u = 32'hFFFF_FFFF;
    end else begin
      if ((a_w == 32'sh8000_0000) && (b_w == -32'sh1)) begin
        divw_s = a_w;
        remw_s = 32'sh0;
      end else begin
        divw_s = a_w / b_w;
        remw_s = a_w % b_w;
      end
      divuw_u = a_i[31:0] / b_i[31:0];
      remuw_u = a_i[31:0] % b_i[31:0];
    end
  end

  always_comb begin
    result_o = 64'h0;
    case (op_i)
      MDU_MUL:    result_o = prod_uu[63:0];
      MDU_MULH:   result_o = prod_ss[127:64];
      MDU_MULHSU: result_o = prod_su[127:64];
      MDU_MULHU:  result_o = prod_uu[127:64];
      MDU_DIV:    result_o = div_s;
      MDU_DIVU:   result_o = div_u;
      MDU_REM:    result_o = rem_s;
      MDU_REMU:   result_o = rem_u;
      MDU_MULW:   result_o = {{32{prod_w_lo[31]}}, prod_w_lo};
      MDU_DIVW:   result_o = {{32{divw_s[31]}}, divw_s};
      MDU_DIVUW:  result_o = {{32{divuw_u[31]}}, divuw_u};
      MDU_REMW:   result_o = {{32{remw_s[31]}}, remw_s};
      MDU_REMUW:  result_o = {{32{remuw_u[31]}}, remuw_u};
      default:    result_o = 64'h0;
    endcase
  end

endmodule
