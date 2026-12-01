// RV64I + Zicsr/Zifencei decoder for the M1 in-order reference core.
// No M, A, F, D, or compressed instructions at M1.
module decoder #(
  parameter bit CSR_IMMEDIATE = 1'b0
) (
  input logic [31:0] instr_i,
  output decoded_t dec_o
);

  import core_pkg::*;

  logic [6:0] opcode;
  logic [2:0] funct3;
  logic [6:0] funct7;
  logic [5:0] funct6;
  logic [4:0] funct5;
  logic [11:0] imm_i;
  logic [11:0] imm_s;
  logic [12:0] imm_b;
  logic [19:0] imm_u;
  logic [20:0] imm_j;

  assign opcode = instr_i[6:0];
  assign funct3 = instr_i[14:12];
  assign funct7 = instr_i[31:25];
  assign funct6 = instr_i[31:26];
  assign funct5 = instr_i[31:27];
  assign imm_i = instr_i[31:20];
  assign imm_s = {instr_i[31:25], instr_i[11:7]};
  assign imm_b = {instr_i[31], instr_i[7], instr_i[30:25], instr_i[11:8], 1'b0};
  assign imm_u = instr_i[31:12];
  assign imm_j = {instr_i[31], instr_i[19:12], instr_i[20], instr_i[30:21], 1'b0};

  always_comb begin
    dec_o = '0;
    dec_o.rs1 = instr_i[19:15];
    dec_o.rs2 = instr_i[24:20];
    dec_o.rd = instr_i[11:7];
    dec_o.illegal = 1'b1;

    case (opcode)
      7'b0110111: begin  // LUI
        dec_o.illegal = 1'b0;
        dec_o.imm = {{32{imm_u[19]}}, imm_u, 12'h000};
        dec_o.alu_op = ALU_ADD;
        dec_o.alu_a_zero = 1'b1;
        dec_o.alu_b_imm = 1'b1;
        dec_o.reg_write = 1'b1;
      end
      7'b0010111: begin  // AUIPC
        dec_o.illegal = 1'b0;
        dec_o.imm = {{32{imm_u[19]}}, imm_u, 12'h000};
        dec_o.alu_op = ALU_ADD;
        dec_o.alu_a_pc = 1'b1;
        dec_o.alu_b_imm = 1'b1;
        dec_o.reg_write = 1'b1;
      end
      7'b1101111: begin  // JAL
        dec_o.illegal = 1'b0;
        dec_o.imm = {{43{imm_j[20]}}, imm_j};
        dec_o.jal = 1'b1;
        dec_o.reg_write = 1'b1;
        dec_o.alu_op = ALU_ADD;
      end
      7'b1100111: begin  // JALR
        if (funct3 == 3'b000) begin
          dec_o.illegal = 1'b0;
          dec_o.imm = {{52{imm_i[11]}}, imm_i};
          dec_o.jalr = 1'b1;
          dec_o.uses_rs1 = 1'b1;
          dec_o.reg_write = 1'b1;
          dec_o.alu_op = ALU_ADD;
        end
      end
      7'b1100011: begin  // branches
        case (funct3)
          3'b000: begin dec_o.illegal = 1'b0; dec_o.branch_op = BR_EQ;  end
          3'b001: begin dec_o.illegal = 1'b0; dec_o.branch_op = BR_NE;  end
          3'b100: begin dec_o.illegal = 1'b0; dec_o.branch_op = BR_LT;  end
          3'b101: begin dec_o.illegal = 1'b0; dec_o.branch_op = BR_GE;  end
          3'b110: begin dec_o.illegal = 1'b0; dec_o.branch_op = BR_LTU; end
          3'b111: begin dec_o.illegal = 1'b0; dec_o.branch_op = BR_GEU; end
          default: begin end
        endcase
        if (!dec_o.illegal) begin
          dec_o.imm = {{51{imm_b[12]}}, imm_b};
          dec_o.branch = 1'b1;
          dec_o.uses_rs1 = 1'b1;
          dec_o.uses_rs2 = 1'b1;
        end
      end
      7'b0000011: begin  // loads
        dec_o.illegal = 1'b0;
        dec_o.imm = {{52{imm_i[11]}}, imm_i};
        dec_o.mem_read = 1'b1;
        dec_o.uses_rs1 = 1'b1;
        dec_o.reg_write = 1'b1;
        dec_o.alu_op = ALU_ADD;
        dec_o.alu_b_imm = 1'b1;
        case (funct3)
          3'b000: begin dec_o.mem_size = 2'd0; end
          3'b001: begin dec_o.mem_size = 2'd1; end
          3'b010: begin dec_o.mem_size = 2'd2; end
          3'b011: begin dec_o.mem_size = 2'd3; end
          3'b100: begin dec_o.mem_size = 2'd0; dec_o.mem_unsigned = 1'b1; end
          3'b101: begin dec_o.mem_size = 2'd1; dec_o.mem_unsigned = 1'b1; end
          3'b110: begin dec_o.mem_size = 2'd2; dec_o.mem_unsigned = 1'b1; end
          default: dec_o.illegal = 1'b1;
        endcase
      end
      7'b0100011: begin  // stores
        dec_o.illegal = 1'b0;
        dec_o.imm = {{52{imm_s[11]}}, imm_s};
        dec_o.mem_write = 1'b1;
        dec_o.uses_rs1 = 1'b1;
        dec_o.uses_rs2 = 1'b1;
        dec_o.alu_op = ALU_ADD;
        dec_o.alu_b_imm = 1'b1;
        case (funct3)
          3'b000: begin dec_o.mem_size = 2'd0; end
          3'b001: begin dec_o.mem_size = 2'd1; end
          3'b010: begin dec_o.mem_size = 2'd2; end
          3'b011: begin dec_o.mem_size = 2'd3; end
          default: dec_o.illegal = 1'b1;
        endcase
      end
      7'b0010011: begin  // OP-IMM
        dec_o.illegal = 1'b0;
        dec_o.uses_rs1 = 1'b1;
        dec_o.alu_b_imm = 1'b1;
        dec_o.reg_write = 1'b1;
        case (funct3)
          3'b000: begin dec_o.alu_op = ALU_ADD;  dec_o.imm = {{52{imm_i[11]}}, imm_i}; end
          3'b010: begin dec_o.alu_op = ALU_SLT;  dec_o.imm = {{52{imm_i[11]}}, imm_i}; end
          3'b011: begin dec_o.alu_op = ALU_SLTU; dec_o.imm = {{52{imm_i[11]}}, imm_i}; end
          3'b100: begin dec_o.alu_op = ALU_XOR;  dec_o.imm = {{52{imm_i[11]}}, imm_i}; end
          3'b110: begin dec_o.alu_op = ALU_OR;   dec_o.imm = {{52{imm_i[11]}}, imm_i}; end
          3'b111: begin dec_o.alu_op = ALU_AND;  dec_o.imm = {{52{imm_i[11]}}, imm_i}; end
          3'b001: begin
            if (funct6 == 6'b000000) begin
              dec_o.alu_op = ALU_SLL;
              dec_o.imm = {58'h0, instr_i[25:20]};
            end else begin
              dec_o.illegal = 1'b1;
            end
          end
          3'b101: begin
            if (funct6 == 6'b000000) begin
              dec_o.alu_op = ALU_SRL;
              dec_o.imm = {58'h0, instr_i[25:20]};
            end else if (funct6 == 6'b010000) begin
              dec_o.alu_op = ALU_SRA;
              dec_o.imm = {58'h0, instr_i[25:20]};
            end else begin
              dec_o.illegal = 1'b1;
            end
          end
          default: dec_o.illegal = 1'b1;
        endcase
      end
      7'b0011011: begin  // OP-IMM-32
        dec_o.illegal = 1'b0;
        dec_o.uses_rs1 = 1'b1;
        dec_o.alu_b_imm = 1'b1;
        dec_o.reg_write = 1'b1;
        dec_o.word_op = 1'b1;
        case (funct3)
          3'b000: begin dec_o.alu_op = ALU_ADD; dec_o.imm = {{52{imm_i[11]}}, imm_i}; end
          3'b001: begin
            if (funct7 == 7'b0000000) begin
              dec_o.alu_op = ALU_SLL;
              dec_o.imm = {59'h0, instr_i[24:20]};
            end else begin
              dec_o.illegal = 1'b1;
            end
          end
          3'b101: begin
            if (funct7 == 7'b0000000) begin
              dec_o.alu_op = ALU_SRL;
              dec_o.imm = {59'h0, instr_i[24:20]};
            end else if (funct7 == 7'b0100000) begin
              dec_o.alu_op = ALU_SRA;
              dec_o.imm = {59'h0, instr_i[24:20]};
            end else begin
              dec_o.illegal = 1'b1;
            end
          end
          default: dec_o.illegal = 1'b1;
        endcase
      end
      7'b0110011: begin  // OP
        dec_o.illegal = 1'b0;
        dec_o.uses_rs1 = 1'b1;
        dec_o.uses_rs2 = 1'b1;
        dec_o.reg_write = 1'b1;
        if (funct7 == 7'b0000000) begin
          case (funct3)
            3'b000: dec_o.alu_op = ALU_ADD;
            3'b001: dec_o.alu_op = ALU_SLL;
            3'b010: dec_o.alu_op = ALU_SLT;
            3'b011: dec_o.alu_op = ALU_SLTU;
            3'b100: dec_o.alu_op = ALU_XOR;
            3'b101: dec_o.alu_op = ALU_SRL;
            3'b110: dec_o.alu_op = ALU_OR;
            3'b111: dec_o.alu_op = ALU_AND;
          endcase
        end else if (funct7 == 7'b0100000) begin
          case (funct3)
            3'b000: dec_o.alu_op = ALU_SUB;
            3'b101: dec_o.alu_op = ALU_SRA;
            default: dec_o.illegal = 1'b1;
          endcase
        end else if (funct7 == 7'b0000001) begin
          case (funct3)
            3'b000: dec_o.mdu_op = MDU_MUL;
            3'b001: dec_o.mdu_op = MDU_MULH;
            3'b010: dec_o.mdu_op = MDU_MULHSU;
            3'b011: dec_o.mdu_op = MDU_MULHU;
            3'b100: dec_o.mdu_op = MDU_DIV;
            3'b101: dec_o.mdu_op = MDU_DIVU;
            3'b110: dec_o.mdu_op = MDU_REM;
            3'b111: dec_o.mdu_op = MDU_REMU;
          endcase
        end else begin
          dec_o.illegal = 1'b1;
        end
      end
      7'b0111011: begin  // OP-32
        dec_o.illegal = 1'b0;
        dec_o.uses_rs1 = 1'b1;
        dec_o.uses_rs2 = 1'b1;
        dec_o.reg_write = 1'b1;
        dec_o.word_op = 1'b1;
        if (funct7 == 7'b0000000) begin
          case (funct3)
            3'b000: dec_o.alu_op = ALU_ADD;
            3'b001: dec_o.alu_op = ALU_SLL;
            3'b101: dec_o.alu_op = ALU_SRL;
            default: dec_o.illegal = 1'b1;
          endcase
        end else if (funct7 == 7'b0100000) begin
          case (funct3)
            3'b000: dec_o.alu_op = ALU_SUB;
            3'b101: dec_o.alu_op = ALU_SRA;
            default: dec_o.illegal = 1'b1;
          endcase
        end else if (funct7 == 7'b0000001) begin
          case (funct3)
            3'b000: dec_o.mdu_op = MDU_MULW;
            3'b100: dec_o.mdu_op = MDU_DIVW;
            3'b101: dec_o.mdu_op = MDU_DIVUW;
            3'b110: dec_o.mdu_op = MDU_REMW;
            3'b111: dec_o.mdu_op = MDU_REMUW;
            default: dec_o.illegal = 1'b1;
          endcase
        end else begin
          dec_o.illegal = 1'b1;
        end
      end
      7'b0101111: begin  // A extension: LR/SC and AMO
        dec_o.illegal = 1'b0;
        dec_o.reg_write = 1'b1;
        dec_o.imm = 64'h0;
        dec_o.alu_op = ALU_ADD;
        dec_o.alu_b_imm = 1'b1;
        case (funct3)
          3'b010: dec_o.mem_size = 2'd2;  // .W
          3'b011: dec_o.mem_size = 2'd3;  // .D
          default: dec_o.illegal = 1'b1;
        endcase
        case (funct5)
          5'b00010: begin  // LR
            dec_o.lr = 1'b1;
            dec_o.uses_rs1 = 1'b1;
            dec_o.mem_read = 1'b1;
            dec_o.amo_op = funct5;
          end
          5'b00011: begin  // SC
            dec_o.sc = 1'b1;
            dec_o.uses_rs1 = 1'b1;
            dec_o.uses_rs2 = 1'b1;
            dec_o.mem_write = 1'b1;
            dec_o.amo_op = funct5;
          end
          5'b00000, 5'b00001, 5'b00100, 5'b01000,
          5'b01100, 5'b10000, 5'b10100, 5'b11000, 5'b11100: begin
            dec_o.amo = 1'b1;
            dec_o.uses_rs1 = 1'b1;
            dec_o.uses_rs2 = 1'b1;
            dec_o.mem_read = 1'b1;
            dec_o.mem_write = 1'b1;
            dec_o.amo_op = funct5;
          end
          default: dec_o.illegal = 1'b1;
        endcase
      end
      7'b0001111: begin  // FENCE / FENCE.I
        if (funct3 == 3'b000) begin
          dec_o.illegal = 1'b0;
          dec_o.fence = 1'b1;
        end else if (funct3 == 3'b001) begin
          dec_o.illegal = 1'b0;
          dec_o.fence_i = 1'b1;
        end
      end
      7'b1110011: begin  // Zicsr + MRET/SRET; ECALL/EBREAK are M2 work
        dec_o.csr_addr = instr_i[31:20];
        dec_o.csr_op = funct3;
        if (CSR_IMMEDIATE) begin
          // CSR immediate forms encode the 5-bit source in the rs1 field.
          dec_o.imm = {59'h0, instr_i[19:15]};
        end
        dec_o.reg_write = (instr_i[11:7] != 5'd0);
        case (funct3)
          3'b000: begin
            if ((funct7 == 7'b0001001) && (instr_i[11:7] == 5'd0)) begin
              dec_o.illegal = 1'b0;
              dec_o.sfence_vma = 1'b1;
              dec_o.uses_rs1 = 1'b1;
              dec_o.uses_rs2 = 1'b1;
            end else if ((funct7 == 7'b0011000) && (instr_i[19:15] == 5'd0) &&
                         (instr_i[24:20] == 5'b00010)) begin
              dec_o.illegal = 1'b0;
              dec_o.mret = 1'b1;
              dec_o.csr_read = 1'b1;
              dec_o.csr_addr = 12'h341;  // mepc
            end else if ((funct7 == 7'b0001000) && (instr_i[19:15] == 5'd0) &&
                         (instr_i[24:20] == 5'b00010)) begin
              dec_o.illegal = 1'b0;
              dec_o.sret = 1'b1;
              dec_o.csr_read = 1'b1;
              dec_o.csr_addr = 12'h141;  // sepc
            end else if ((funct7 == 7'b0001000) && (instr_i[19:15] == 5'd0) &&
                         (instr_i[24:20] == 5'b00101) &&
                         (instr_i[11:7] == 5'd0)) begin
              dec_o.illegal = 1'b0;  // WFI is a no-op in simulation
            end else if ((funct7 == 7'b0000000) && (instr_i[19:15] == 5'd0) &&
                         (instr_i[11:7] == 5'd0)) begin
              if (instr_i[20] == 1'b0) begin
                dec_o.illegal = 1'b0;
                dec_o.ecall = 1'b1;
              end else begin
                dec_o.illegal = 1'b0;
                dec_o.ebreak = 1'b1;
              end
              dec_o.csr_read = 1'b1;
              dec_o.csr_addr = 12'h305;  // mtvec
            end
          end
          3'b001: begin dec_o.illegal = 1'b0; dec_o.csr_read = 1'b1; dec_o.uses_rs1 = 1'b1; dec_o.csr_write = 1'b1; end
          3'b010: begin dec_o.illegal = 1'b0; dec_o.csr_read = 1'b1; dec_o.uses_rs1 = 1'b1; dec_o.csr_write = (instr_i[19:15] != 5'd0); end
          3'b011: begin dec_o.illegal = 1'b0; dec_o.csr_read = 1'b1; dec_o.uses_rs1 = 1'b1; dec_o.csr_write = (instr_i[19:15] != 5'd0); end
          3'b101: begin dec_o.illegal = 1'b0; dec_o.csr_read = 1'b1; dec_o.csr_write = 1'b1; end
          3'b110: begin dec_o.illegal = 1'b0; dec_o.csr_read = 1'b1; dec_o.csr_write = (instr_i[19:15] != 5'd0); end
          3'b111: begin dec_o.illegal = 1'b0; dec_o.csr_read = 1'b1; dec_o.csr_write = (instr_i[19:15] != 5'd0); end
          default: begin end
        endcase
        // The M1 reference does not implement Smdbltrp mnstatus. The p-tests
        // install a local mtvec around this optional write and expect an
        // illegal-instruction trap if it is unsupported.
        if (dec_o.csr_addr == 12'h744) begin
          dec_o.illegal = 1'b1;
        end
      end
      default: begin end
    endcase
  end

endmodule
