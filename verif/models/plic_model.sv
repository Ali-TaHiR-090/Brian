// M2 behavioral PLIC with 31 sources and M/S contexts for one hart.
// Source 10 is intended for UART0. Reads are combinational; claim reads have
// the standard side effect at the following clock edge.
module plic_model (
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

  input logic [31:0] src_irq_i,
  output logic meip_o,
  output logic seip_o
);

  localparam logic [63:0] PLIC_BASE = 64'h0000_0000_0C00_0000;
  localparam logic [63:0] PLIC_END  = 64'h0000_0000_1000_0000;

  localparam int unsigned NUM_SOURCES = 31;

  logic [31:0] priority_q [1:NUM_SOURCES];
  logic [31:0] enable_q [0:1];
  logic [31:0] threshold_q [0:1];
  logic [31:0] pending_q;
  logic [31:0] claimed_q;

  logic hit;
  logic [63:0] off;
  logic is_priority;
  logic is_pending;
  logic is_enable;
  logic is_threshold;
  logic is_claim;
  logic [4:0] source_idx;
  logic context_idx;
  logic [31:0] claim_source [0:1];

  assign off = req_addr_i - PLIC_BASE;
  assign hit = (req_addr_i >= PLIC_BASE) && (req_addr_i < PLIC_END);
  assign resp_valid_o = req_valid_i && hit;
  assign resp_error_o = req_valid_i && !hit;

  assign is_priority = (off < 64'h0000_0000_0000_0100);
  assign is_pending  = (off >= 64'h0000_0000_0000_1000) &&
                       (off < 64'h0000_0000_0000_1080);
  assign is_enable   = (off >= 64'h0000_0000_0000_2000) &&
                       (off < 64'h0000_0000_0000_2100);
  assign is_threshold = (off == 64'h0000_0000_0020_0000) ||
                        (off == 64'h0000_0000_0020_1000);
  assign is_claim = (off == 64'h0000_0000_0020_0004) ||
                    (off == 64'h0000_0000_0020_1004);

  assign source_idx = off[6:2];
  assign context_idx = ((off >= 64'h0000_0000_0000_2080) &&
                        (off < 64'h0000_0000_0000_2100)) ||
                       (off == 64'h0000_0000_0020_1000) ||
                       (off == 64'h0000_0000_0020_1004) ? 1'b1 : 1'b0;

  // One-source priority selection is enough for the UART-only v1 platform,
  // but the register file permits additional sources.
  always_comb begin
    claim_source[0] = 32'h0;
    claim_source[1] = 32'h0;
    for (int unsigned s = 1; s <= NUM_SOURCES; s++) begin
      if (pending_q[s] && enable_q[0][s] && (priority_q[s] > threshold_q[0])) begin
        claim_source[0] = s[31:0];
      end
      if (pending_q[s] && enable_q[1][s] && (priority_q[s] > threshold_q[1])) begin
        claim_source[1] = s[31:0];
      end
    end
  end

  assign meip_o = (claim_source[0] != 32'h0);
  assign seip_o = (claim_source[1] != 32'h0);

  always_comb begin
    resp_rdata_o = 64'h0;
    if (is_priority && (source_idx >= 5'd1)) begin
      resp_rdata_o = {32'h0, priority_q[source_idx]};
    end else if (is_pending) begin
      resp_rdata_o = {32'h0, pending_q};
    end else if (is_enable) begin
      resp_rdata_o = {32'h0, enable_q[context_idx]};
    end else if (is_threshold) begin
      resp_rdata_o = {32'h0, threshold_q[context_idx]};
    end else if (is_claim) begin
      resp_rdata_o = {32'h0, claim_source[context_idx]};
    end
  end

  always_ff @(posedge clk_i) begin
    if (!rst_ni) begin
      pending_q <= 32'h0;
      claimed_q <= 32'h0;
      enable_q[0] <= 32'h0;
      enable_q[1] <= 32'h0;
      threshold_q[0] <= 32'h0;
      threshold_q[1] <= 32'h0;
      for (int unsigned s = 1; s <= NUM_SOURCES; s++) begin
        priority_q[s] <= 32'h0;
      end
    end else begin
      // Gateway: latch a source while it is high and not claimed.
      for (int unsigned s = 1; s <= NUM_SOURCES; s++) begin
        if (src_irq_i[s] && !claimed_q[s]) begin

          pending_q[s] <= 1'b1;
        end
      end

      if (req_valid_i && req_write_i && hit) begin
        if (is_priority && (source_idx >= 5'd1)) begin
          for (int unsigned i = 0; i < 4; i++) begin
            if (req_wstrb_i[i]) priority_q[source_idx][8*i +: 8] <= req_wdata_i[8*i +: 8];
          end
        end
        if (is_enable) begin
          for (int unsigned i = 0; i < 4; i++) begin
            if (req_wstrb_i[i]) enable_q[context_idx][8*i +: 8] <= req_wdata_i[8*i +: 8];
          end
        end
        if (is_threshold) begin
          for (int unsigned i = 0; i < 4; i++) begin
            if (req_wstrb_i[i]) threshold_q[context_idx][8*i +: 8] <= req_wdata_i[8*i +: 8];
          end
        end
        if (is_claim) begin
          // Complete: drop the claimed marker. If the level is still high,
          // the gateway above can re-latch it.
          if (req_wdata_i[4:0] >= 5'd1) begin
            claimed_q[req_wdata_i[4:0]] <= 1'b0;
            if (src_irq_i[req_wdata_i[4:0]]) pending_q[req_wdata_i[4:0]] <= 1'b1;
          end
        end
      end

      // Claim is a read with a side effect.
      if (req_valid_i && !req_write_i && is_claim) begin
        if (claim_source[context_idx] != 32'h0) begin
          pending_q[claim_source[context_idx][4:0]] <= 1'b0;
          claimed_q[claim_source[context_idx][4:0]] <= 1'b1;
        end
      end
    end
  end

endmodule
