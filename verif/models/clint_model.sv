// M2 behavioral CLINT: msip, mtimecmp, mtime for one hart.
// Reads are combinational; writes and mtime are synchronous. This is a
// platform model, not a timing-accurate CLINT.
module clint_model (
  input logic clk_i,
  input logic rst_ni,

  input logic req_valid_i,
  input logic req_write_i,
  input logic [63:0] req_addr_i,
  input logic [63:0] req_wdata_i,
  input logic [7:0] req_wstrb_i,

  output logic resp_valid_o,
  output logic [63:0] resp_rdata_o,
  output logic resp_error_o,

  output logic mtip_o,
  output logic msip_o,
  output logic [63:0] mtime_o
);

  localparam logic [63:0] CLINT_BASE = 64'h0000_0000_0200_0000;
  localparam logic [63:0] CLINT_END  = 64'h0000_0000_0201_0000;
  localparam logic [63:0] MSIP_OFF   = 64'h0000_0000_0000_0000;
  localparam logic [63:0] MTIMECMP_OFF = 64'h0000_0000_0000_4000;
  localparam logic [63:0] MTIME_OFF  = 64'h0000_0000_0000_BFF8;

  logic [31:0] msip_q;
  logic [63:0] mtimecmp_q;
  logic [63:0] mtime_q;

  logic hit;
  logic msip_hit;
  logic mtimecmp_hit;
  logic mtime_hit;
  logic [63:0] off;

  assign off = req_addr_i - CLINT_BASE;
  assign hit = (req_addr_i >= CLINT_BASE) && (req_addr_i < CLINT_END);
  assign msip_hit = (off == MSIP_OFF);
  assign mtimecmp_hit = (off == MTIMECMP_OFF);
  assign mtime_hit = (off == MTIME_OFF);

  assign resp_valid_o = req_valid_i && hit;
  assign resp_error_o = req_valid_i && !hit;
  assign mtip_o = (mtime_q >= mtimecmp_q);
  assign msip_o = msip_q[0];
  assign mtime_o = mtime_q;

  always_comb begin
    resp_rdata_o = 64'h0;
    if (msip_hit) begin
      resp_rdata_o = {32'h0, msip_q};
    end else if (mtimecmp_hit) begin
      resp_rdata_o = mtimecmp_q;
    end else if (mtime_hit) begin
      resp_rdata_o = mtime_q;
    end
  end

  always_ff @(posedge clk_i) begin
    if (!rst_ni) begin
      msip_q <= 32'h0;
      mtimecmp_q <= 64'hFFFF_FFFF_FFFF_FFFF;
      mtime_q <= 64'h0;
    end else begin
      mtime_q <= mtime_q + 64'h1;
      if (req_valid_i && req_write_i && hit) begin
        if (msip_hit) begin
          for (int unsigned i = 0; i < 4; i++) begin
            if (req_wstrb_i[i]) msip_q[8*i +: 8] <= req_wdata_i[8*i +: 8];
          end
        end
        if (mtimecmp_hit) begin
          for (int unsigned i = 0; i < 8; i++) begin
            if (req_wstrb_i[i]) mtimecmp_q[8*i +: 8] <= req_wdata_i[8*i +: 8];
          end
        end
        if (mtime_hit) begin
          for (int unsigned i = 0; i < 8; i++) begin
            if (req_wstrb_i[i]) mtime_q[8*i +: 8] <= req_wdata_i[8*i +: 8];
          end
        end
      end
    end
  end

endmodule
