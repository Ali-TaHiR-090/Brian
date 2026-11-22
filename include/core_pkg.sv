package core_pkg;

  // Platform physical map (byte addresses). Constants are added as the
  // corresponding M0/M2 models appear; this package avoids unused symbols.
  localparam logic [63:0] FINISHER_BASE  = 64'h0000_0000_0010_0000;
  localparam logic [63:0] UART_BASE      = 64'h0000_0000_1000_0000;
  localparam logic [63:0] RAM_BASE       = 64'h0000_0000_8000_0000;
  localparam logic [63:0] RAM_END        = 64'h0000_0000_8800_0000;

  // M0 behavioral-model sizes. These are not the final cache sizes.
  localparam int unsigned TOY_MEM_BYTES = 4096;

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
