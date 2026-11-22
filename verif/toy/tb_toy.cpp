// M0 Verilator smoke harness. Not part of the synthesizable design.
#include "Vtoy_top.h"
#include "verilated.h"

#include <cstdio>
#include <cstdlib>
#include <string>

namespace {
constexpr int kResetCycles = 8;
constexpr int kMaxCycles = 20000;
constexpr const char* kExpected = "M0 hello\n";
}  // namespace

int main(int argc, char** argv) {
  Verilated::commandArgs(argc, argv);
  auto* dut = new Vtoy_top;

  dut->clk_i = 0;
  dut->rst_ni = 0;

  auto tick = [&]() {
    dut->clk_i = 0;
    dut->eval();
    dut->clk_i = 1;
    dut->eval();
  };

  for (int i = 0; i < kResetCycles; ++i) {
    tick();
  }
  dut->rst_ni = 1;
  tick();

  std::string transcript;
  bool done = false;
  int cycles = 0;
  for (; cycles < kMaxCycles && !done; ++cycles) {
    tick();
    if (dut->uart_tx_valid_o) {
      transcript.push_back(static_cast<char>(dut->uart_tx_data_o));
    }
    done = dut->done_o;
  }

  const bool pass = dut->pass_o;
  const bool transcript_ok = (transcript == kExpected);

  std::printf("M0 toy cycles: %d\n", cycles);
  std::printf("M0 UART transcript: ");
  for (char c : transcript) {
    if (c == '\n') {
      std::printf("\\n");
    } else if (c == '\r') {
      std::printf("\\r");
    } else {
      std::putchar(c);
    }
  }
  std::printf("\n");

  if (!done) {
    std::printf("FAIL: timeout waiting for finisher\n");
  } else if (!pass) {
    std::printf("FAIL: controller or finisher reported failure\n");
  } else if (!transcript_ok) {
    std::printf("FAIL: UART transcript mismatch (expected \"M0 hello\\\\n\")\n");
  } else {
    std::printf("PASS: M0 toy smoke (memory, UART, finisher)\n");
  }

  delete dut;
  return (done && pass && transcript_ok) ? 0 : 1;
}
