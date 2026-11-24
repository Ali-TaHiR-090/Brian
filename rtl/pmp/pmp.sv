// Eight-entry physical memory protection checker (M2).
// Supports NA4, NAPOT, and TOR; M-mode checks only locked matching entries,
// while S/U accesses require a matching entry. The checker is combinational
// and is used at execute/fetch boundaries by the in-order reference core.
module pmp (
  input logic [1:0] priv_i,
  input logic [63:0] pmpcfg_i,
  input logic [511:0] pmpaddr_i,
  input logic [1:0] req_type_i,
  input logic [63:0] addr_i,
  output logic allow_o
);

  localparam logic [1:0] ACCESS_LOAD  = 2'd0;
  localparam logic [1:0] ACCESS_STORE = 2'd1;
  localparam logic [1:0] ACCESS_FETCH = 2'd2;

  localparam logic [1:0] PMP_MODE_OFF   = 2'b00;
  localparam logic [1:0] PMP_MODE_TOR   = 2'b01;
  localparam logic [1:0] PMP_MODE_NA4   = 2'b10;
  localparam logic [1:0] PMP_MODE_NAPOT = 2'b11;

  logic [7:0] cfg [0:7];
  logic [63:0] pmp_addr [0:7];
  logic [63:0] access_word;
  logic match_found;
  logic match_locked;
  logic [2:0] match_perm;
  logic [63:0] entry_word;
  logic [63:0] napot_mask;
  logic [63:0] tor_lo;
  logic [63:0] tor_hi;
  logic entry_match;

  assign access_word = addr_i >> 2;

  always_comb begin
    for (int unsigned i = 0; i < 8; i++) begin
      cfg[i] = pmpcfg_i[8*i +: 8];
      pmp_addr[i] = pmpaddr_i[64*i +: 64];
    end
  end

  always_comb begin
    match_found = 1'b0;
    match_locked = 1'b0;
    match_perm = 3'b000;
    entry_word = 64'h0;
    napot_mask = 64'h0;
    tor_lo = 64'h0;
    tor_hi = 64'h0;
    entry_match = 1'b0;

    // Iterate high-to-low so the lowest-numbered matching entry wins.
    for (int unsigned i = 8; i > 0; i--) begin
      entry_word = pmp_addr[i-1];
      tor_lo = (i == 1) ? 64'h0 : {pmp_addr[i-2][61:0], 2'b00};
      tor_hi = {entry_word[61:0], 2'b00};
      napot_mask = 64'h0;
      for (int unsigned b = 0; b < 64; b++) begin
        if (entry_word[b]) napot_mask[b] = 1'b1;
        else break;
      end

      case (cfg[i-1][4:3])
        PMP_MODE_OFF: entry_match = 1'b0;
        PMP_MODE_TOR: entry_match = (addr_i >= tor_lo) && (addr_i < tor_hi) &&
                                   (tor_hi > tor_lo);
        PMP_MODE_NA4: entry_match = (access_word == entry_word);
        PMP_MODE_NAPOT: entry_match =
            ((access_word & ~napot_mask) == (entry_word & ~napot_mask));
        default: entry_match = 1'b0;
      endcase

      if (entry_match) begin
        match_found = 1'b1;
        match_locked = cfg[i-1][7];
        match_perm = cfg[i-1][2:0];
      end
    end
  end

  always_comb begin
    allow_o = 1'b0;
    if (priv_i == 2'b11) begin
      // M-mode is unrestricted unless a locked entry matches.
      if (!match_found || !match_locked) allow_o = 1'b1;
      else begin
        case (req_type_i)
          ACCESS_LOAD:  allow_o = match_perm[0];
          ACCESS_STORE: allow_o = match_perm[1];
          ACCESS_FETCH: allow_o = match_perm[2];
          default:      allow_o = 1'b0;
        endcase
      end
    end else if (match_found) begin
      case (req_type_i)
        ACCESS_LOAD:  allow_o = match_perm[0];
        ACCESS_STORE: allow_o = match_perm[1];
        ACCESS_FETCH: allow_o = match_perm[2];
        default:      allow_o = 1'b0;
      endcase
    end
  end

endmodule
