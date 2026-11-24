// M2 CLINT model smoke test.
#include "Vclint_model.h"
#include "verilated.h"

#include <cstdint>
#include <cstdio>

namespace {
constexpr uint64_t kClintBase = 0x0000000002000000ull;
constexpr uint64_t kMsip = kClintBase + 0x0;
constexpr uint64_t kMtimecmp = kClintBase + 0x4000;
constexpr uint64_t kMtime = kClintBase + 0xBFF8;

struct Bench {
  Vclint_model* dut;
  explicit Bench(Vclint_model* d) : dut(d) {}

  void tick() {
    dut->clk_i = 0;
    dut->eval();
    dut->clk_i = 1;
    dut->eval();
  }

  void write64(uint64_t addr, uint64_t data) {
    dut->req_valid_i = 1;
    dut->req_write_i = 1;
    dut->req_addr_i = addr;
    dut->req_wdata_i = data;
    dut->req_wstrb_i = 0xFF;
    tick();
    dut->req_valid_i = 0;
    dut->req_write_i = 0;
  }

  uint64_t read64(uint64_t addr) {
    dut->req_valid_i = 1;
    dut->req_write_i = 0;
    dut->req_addr_i = addr;
    dut->req_wdata_i = 0;
    dut->req_wstrb_i = 0;
    dut->eval();
    uint64_t value = dut->resp_rdata_o;
    bool err = dut->resp_error_o;
    if (err) {
      std::printf("FAIL: CLINT read error at 0x%llx\n",
                  (unsigned long long)addr);
    }
    tick();
    dut->req_valid_i = 0;
    return value;
  }
};
}  // namespace

int main(int argc, char** argv) {
  Verilated::commandArgs(argc, argv);
  auto* dut = new Vclint_model;
  dut->clk_i = 0;
  dut->rst_ni = 0;
  dut->req_valid_i = 0;
  dut->req_write_i = 0;
  dut->req_addr_i = 0;
  dut->req_wdata_i = 0;
  dut->req_wstrb_i = 0;

  for (int i = 0; i < 4; ++i) {
    dut->clk_i = 0;
    dut->eval();
    dut->clk_i = 1;
    dut->eval();
  }
  dut->rst_ni = 1;

  Bench b(dut);
  uint64_t t0 = b.read64(kMtime);
  b.write64(kMtimecmp, t0 + 20);
  bool fired = false;
  for (int i = 0; i < 40; ++i) {
    b.tick();
    if (dut->mtip_o) fired = true;
  }

  b.write64(kMsip, 1);
  bool msip_set = dut->msip_o;
  b.write64(kMsip, 0);
  bool msip_clear = !dut->msip_o;

  const bool ok = fired && msip_set && msip_clear;
  std::printf("CLINT mtime=%llu mtip=%d msip_set=%d msip_clear=%d\n",
              (unsigned long long)t0, fired, msip_set, msip_clear);
  std::printf(ok ? "PASS: CLINT model\n" : "FAIL: CLINT model\n");
  delete dut;
  return ok ? 0 : 1;
}
