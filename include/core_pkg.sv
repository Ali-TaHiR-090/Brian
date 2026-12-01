package core_pkg;

  // Platform physical map (byte addresses). Constants are added as the
  // corresponding models appear; this package avoids unused symbols.
  localparam logic [63:0] FINISHER_BASE  = 64'h0000_0000_0010_0000;
  localparam logic [63:0] UART_BASE      = 64'h0000_0000_1000_0000;
  localparam logic [63:0] RAM_BASE       = 64'h0000_0000_8000_0000;

  typedef enum logic [3:0] {
    ALU_ADD  = 4'd0,
    ALU_SUB  = 4'd1,
    ALU_AND  = 4'd2,
    ALU_OR   = 4'd3,
    ALU_XOR  = 4'd4,
    ALU_SLL  = 4'd5,
    ALU_SRL  = 4'd6,
    ALU_SRA  = 4'd7,
    ALU_SLT  = 4'd8,
    ALU_SLTU = 4'd9
  } alu_op_t;

  typedef enum logic [2:0] {
    BR_EQ  = 3'd0,
    BR_NE  = 3'd1,
    BR_LT  = 3'd2,
    BR_GE  = 3'd3,
    BR_LTU = 3'd4,
    BR_GEU = 3'd5
  } branch_op_t;

  typedef enum logic [3:0] {
    MDU_NONE  = 4'd0,
    MDU_MUL   = 4'd1,
    MDU_MULH  = 4'd2,
    MDU_MULHSU= 4'd3,
    MDU_MULHU = 4'd4,
    MDU_DIV   = 4'd5,
    MDU_DIVU  = 4'd6,
    MDU_REM   = 4'd7,
    MDU_REMU  = 4'd8,
    MDU_MULW  = 4'd9,
    MDU_DIVW  = 4'd10,
    MDU_DIVUW = 4'd11,
    MDU_REMW  = 4'd12,
    MDU_REMUW = 4'd13
  } mdu_op_t;

  typedef struct packed {
    logic [4:0] rs1;
    logic [4:0] rs2;
    logic [4:0] rd;
    logic [63:0] imm;
    alu_op_t alu_op;
    logic alu_a_pc;
    logic alu_a_zero;
    logic alu_b_imm;
    logic reg_write;
    logic mem_read;
    logic mem_write;
    logic [1:0] mem_size;
    logic mem_unsigned;
    logic branch;
    branch_op_t branch_op;
    logic jal;
    logic jalr;
    logic mret;
    logic sret;
    logic ecall;
    logic ebreak;
    logic csr_read;
    logic csr_write;
    logic [2:0] csr_op;
    logic [11:0] csr_addr;
    logic fence;
    logic fence_i;
    logic word_op;
    logic illegal;
    mdu_op_t mdu_op;
    logic lr;
    logic sc;
    logic amo;
    logic [4:0] amo_op;
    logic sfence_vma;
    logic uses_rs1;
    logic uses_rs2;
  } decoded_t;

  typedef struct packed {
    logic reg_write;
    logic [4:0] rd;
    logic mem_read;
    logic mem_write;
    logic [1:0] mem_size;
    logic mem_unsigned;
    logic fence_i;
    logic illegal;
  } mem_ctrl_t;

  // 16550 register offsets (byte regs).
  localparam logic [2:0] UART_RBR_THR_DLL = 3'd0;
  localparam logic [2:0] UART_IER_DLM     = 3'd1;
  localparam logic [2:0] UART_IIR_FCR     = 3'd2;
  localparam logic [2:0] UART_LCR         = 3'd3;
  localparam logic [2:0] UART_MCR         = 3'd4;
  localparam logic [2:0] UART_LSR         = 3'd5;
  localparam logic [2:0] UART_MSR         = 3'd6;
  localparam logic [2:0] UART_SCR         = 3'd7;

  // 16550 line-status bits used by the M0 model.
  localparam logic [7:0] UART_LSR_THRE = 8'h20;
  localparam logic [7:0] UART_LSR_TEMT = 8'h40;

  localparam logic [31:0] FINISHER_PASS = 32'h0000_5555;
  localparam logic [31:0] FINISHER_FAIL = 32'h0000_3333;

endpackage
