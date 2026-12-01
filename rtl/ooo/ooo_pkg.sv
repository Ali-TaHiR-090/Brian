// M5 out-of-order package: structural sizes and queue payloads.
package ooo_pkg;

  import core_pkg::*;

  localparam int unsigned ROB_DEPTH       = 96;
  localparam int unsigned ROB_IDX_BITS    = 7;
  localparam int unsigned FIB_DEPTH       = 8;
  localparam int unsigned INT_IQ_DEPTH    = 16;
  localparam int unsigned LSU_IQ_DEPTH    = 12;
  localparam int unsigned PRF_ENTRIES     = 160;
  localparam int unsigned TAG_BITS        = 8;
  localparam int unsigned FREE_DEPTH      = 128;
  localparam int unsigned LQ_DEPTH        = 24;
  localparam int unsigned SQ_DEPTH        = 16;
  localparam int unsigned LQ_IDX_BITS     = 5;
  localparam int unsigned SQ_IDX_BITS     = 4;

  typedef struct packed {
    logic valid;
    logic [63:0] pc;
    logic [31:0] instr;
    decoded_t dec;
    logic [TAG_BITS-1:0] dest_tag;
    logic [TAG_BITS-1:0] old_tag;
    logic [TAG_BITS-1:0] src1_tag;
    logic [TAG_BITS-1:0] src2_tag;
    logic has_dest;
    logic [1:0] priv;
    logic done;
    logic exception;
    logic [3:0] cause;
    logic [63:0] tval;
    logic is_sys;
    logic is_store;
    logic [SQ_IDX_BITS-1:0] sq_idx;
    logic store_ready;
    logic [63:0] store_addr;
    logic [63:0] store_data;
    logic is_load;
    logic [LQ_IDX_BITS-1:0] lq_idx;
    logic device;
    logic [63:0] mem_rdata;
    logic branch;
    logic resolved;
    logic taken;
    logic [63:0] target;
    logic [63:0] sys_result;
  } rob_entry_t;

  typedef struct packed {
    logic valid;
    logic [ROB_IDX_BITS-1:0] rob_idx;
    logic [63:0] pc;
    logic [31:0] instr;
    decoded_t dec;
    logic [TAG_BITS-1:0] src1_tag;
    logic [TAG_BITS-1:0] src2_tag;
    logic [TAG_BITS-1:0] dest_tag;
    logic is_mdu;
    logic [SQ_IDX_BITS-1:0] sq_idx;
    logic [LQ_IDX_BITS-1:0] lq_idx;
  } iq_entry_t;

  typedef struct packed {
    logic valid;
    logic [ROB_IDX_BITS-1:0] rob_idx;
    logic addr_valid;
    logic [63:0] addr;
    logic data_valid;
    logic [63:0] data;
    logic [1:0] size;
    logic fault;
  } sq_entry_t;

  typedef struct packed {
    logic valid;
    logic [ROB_IDX_BITS-1:0] rob_idx;
    logic done;
    logic fault;
  } lq_entry_t;

endpackage
