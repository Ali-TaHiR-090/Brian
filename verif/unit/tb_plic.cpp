// M2 PLIC model smoke test: priority, enable, threshold, claim, complete.
#include "Vplic_model.h"
#include "verilated.h"

#include <cstdint>
#include <cstdio>

namespace {
constexpr uint64_t kPlicBase = 0x000000000c000000ull;
constexpr uint64_t kPriority10 = kPlicBase + 0x28;  // 4 * source 10
constexpr uint64_t kEnableS = kPlicBase + 0x2080;   // context 1, source 10 bit
constexpr uint64_t kThresholdS = kPlicBase + 0x201000;
constexpr uint64_t kClaimS = kPlicBase + 0x201004;

struct Bench {
  Vplic_model* dut;
  explicit Bench(Vplic_model* d) : dut(d) {}

  void tick() {
    dut->clk_i = 0;
    dut->eval();
    dut->clk_i = 1;
    dut->eval();
  }

  void write32(uint64_t addr, uint32_t data) {
    dut->req_valid_i = 1;
    dut->req_write_i = 1;
    dut->req_addr_i = addr;
    dut->req_wdata_i = data;
    dut->req_wstrb_i = 0xF;
    tick();
    dut->req_valid_i = 0;
    dut->req_write_i = 0;
  }

  uint32_t read32(uint64_t addr) {
    dut->req_valid_i = 1;
    dut->req_write_i = 0;
    dut->req_addr_i = addr;
    dut->req_wdata_i = 0;
    dut->req_wstrb_i = 0;
    dut->eval();
    uint32_t value = static_cast<uint32_t>(dut->resp_rdata_o);
    bool err = dut->resp_error_o;
    if (err) {
      std::printf("FAIL: PLIC read error at 0x%llx\n",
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
  auto* dut = new Vplic_model;
  dut->clk_i = 0;
  dut->rst_ni = 0;
  dut->req_valid_i = 0;
  dut->req_write_i = 0;
  dut->req_addr_i = 0;
  dut->req_wdata_i = 0;
  dut->req_wstrb_i = 0;
  dut->src_irq_i = 0;

  for (int i = 0; i < 4; ++i) {
    dut->clk_i = 0;
    dut->eval();
    dut->clk_i = 1;
    dut->eval();
  }
  dut->rst_ni = 1;

  Bench b(dut);
  b.write32(kPriority10, 1);
  b.write32(kEnableS, 1u << 10);
  b.write32(kThresholdS, 0);

  dut->src_irq_i = 1u << 10;
  b.tick();
  b.tick();
  bool irq_seen = dut->seip_o;
  uint32_t dbg_priority = b.read32(kPriority10);
  uint32_t dbg_enable = b.read32(kEnableS);
  uint32_t dbg_threshold = b.read32(kThresholdS);
  uint32_t dbg_pending = b.read32(kPlicBase + 0x1000);
  std::printf("PLIC dbg priority=%u enable=0x%x threshold=%u pending=0x%x\n",
              dbg_priority, dbg_enable, dbg_threshold, dbg_pending);

  uint32_t claim = b.read32(kClaimS);
  b.tick();
  bool irq_cleared = !dut->seip_o;

  b.write32(kClaimS, claim);
  dut->src_irq_i = 0;
  b.tick();
  b.tick();

  const bool ok = irq_seen && (claim == 10) && irq_cleared;
  std::printf("PLIC seip=%d claim=%u cleared=%d\n", irq_seen, claim,
              irq_cleared);
  std::printf(ok ? "PASS: PLIC model\n" : "FAIL: PLIC model\n");
  delete dut;
  return ok ? 0 : 1;
}
