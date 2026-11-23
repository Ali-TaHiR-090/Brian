// M1 boot ROM: at 0x1000, AUIPC x5, 0x7ffff; JALR x0, 0(x5).
// AUIPC is used instead of LUI because LUI's 0x80000 would sign-extend to
// 0xffffffff80000000 on RV64 and miss RAM. The ROM is read-only and returns
// NOPs for the rest of its window.
module boot_rom (
  input logic req_valid_i,
  input logic [63:0] req_addr_i,
  output logic resp_valid_o,
  output logic [63:0] resp_rdata_o,
  output logic resp_error_o
);

  localparam logic [63:0] BOOT_ROM_BASE = 64'h0000_0000_0000_1000;
  localparam logic [63:0] BOOT_ROM_END  = 64'h0000_0000_0000_2000;
  localparam logic [31:0] INSN_AUIPC = 32'h7ffff297;
  localparam logic [31:0] INSN_JALR  = 32'h00028067;
  localparam logic [31:0] INSN_NOP   = 32'h00000013;

  logic hit;

  assign hit = (req_addr_i >= BOOT_ROM_BASE) && (req_addr_i < BOOT_ROM_END);
  assign resp_valid_o = req_valid_i && hit;
  assign resp_error_o = req_valid_i && !hit;
  assign resp_rdata_o = (req_addr_i == BOOT_ROM_BASE)
                        ? {INSN_JALR, INSN_AUIPC}
                        : {INSN_NOP, INSN_NOP};

endmodule
