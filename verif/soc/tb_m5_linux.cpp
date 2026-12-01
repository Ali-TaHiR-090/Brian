// M4 Verilator harness: load M-mode firmware, a raw Linux Image, DTB, and
// initramfs into 128 MiB RAM, then drive the BusyBox shell over the UART.
// M4 success requires the initramfs banner, a shell prompt, uname/cpuinfo
// output, and a clean firmware finisher write after poweroff.
#include "Vm5_soc.h"
#include "verilated.h"

#include <chrono>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <fstream>
#include <string>
#include <vector>

namespace {

constexpr uint64_t kRamBase = 0x0000000080000000ull;
constexpr uint64_t kRamBytes = 134217728ull;
constexpr uint64_t kKernelAddr = 0x0000000080200000ull;
constexpr uint64_t kDtbAddr = 0x0000000082200000ull;
constexpr uint64_t kInitrdAddr = 0x0000000084000000ull;
constexpr int kDrainCycles = 8;

#pragma pack(push, 1)
struct Elf64Ehdr {
  unsigned char e_ident[16];
  uint16_t e_type;
  uint16_t e_machine;
  uint32_t e_version;
  uint64_t e_entry;
  uint64_t e_phoff;
  uint64_t e_shoff;
  uint32_t e_flags;
  uint16_t e_ehsize;
  uint16_t e_phentsize;
  uint16_t e_phnum;
  uint16_t e_shentsize;
  uint16_t e_shnum;
  uint16_t e_shstrndx;
};
struct Elf64Phdr {
  uint32_t p_type;
  uint32_t p_flags;
  uint64_t p_offset;
  uint64_t p_vaddr;
  uint64_t p_paddr;
  uint64_t p_filesz;
  uint64_t p_memsz;
  uint64_t p_align;
};
#pragma pack(pop)

void tick(Vm5_soc* dut) {
  dut->clk_i = 0;
  dut->eval();
  dut->clk_i = 1;
  dut->eval();
}

bool in_ram(uint64_t addr, uint64_t size) {
  return addr >= kRamBase && (addr + size) <= (kRamBase + kRamBytes);
}

void load_word(Vm5_soc* dut, uint64_t addr, uint64_t data, uint8_t strobe) {
  dut->load_valid_i = 1;
  dut->load_addr_i = addr;
  dut->load_wdata_i = data;
  dut->load_wstrb_i = strobe;
  tick(dut);
  dut->load_valid_i = 0;
}

bool load_elf(Vm5_soc* dut, const char* path) {
  std::ifstream f(path, std::ios::binary);
  if (!f) {
    std::fprintf(stderr, "cannot open %s\n", path);
    return false;
  }
  std::vector<uint8_t> image((std::istreambuf_iterator<char>(f)),
                             std::istreambuf_iterator<char>());
  if (image.size() < sizeof(Elf64Ehdr)) {
    std::fprintf(stderr, "ELF too short: %s\n", path);
    return false;
  }
  Elf64Ehdr eh;
  std::memcpy(&eh, image.data(), sizeof(eh));
  if (eh.e_ident[0] != 0x7f || eh.e_ident[1] != 'E' ||
      eh.e_ident[2] != 'L' || eh.e_ident[3] != 'F' ||
      eh.e_ident[4] != 2 || eh.e_machine != 243) {
    std::fprintf(stderr, "not a little-endian ELF64 RISC-V file: %s\n", path);
    return false;
  }
  if (eh.e_phoff + (uint64_t)eh.e_phnum * eh.e_phentsize > image.size()) {
    std::fprintf(stderr, "bad program-header range\n");
    return false;
  }
  for (int i = 0; i < eh.e_phnum; ++i) {
    Elf64Phdr ph;
    std::memcpy(&ph, image.data() + eh.e_phoff + (uint64_t)i * eh.e_phentsize,
                sizeof(ph));
    if (ph.p_type != 1) continue;
    if (!in_ram(ph.p_paddr, ph.p_memsz)) {
      std::fprintf(stderr, "segment outside RAM: paddr=0x%llx memsz=0x%llx\n",
                   (unsigned long long)ph.p_paddr,
                   (unsigned long long)ph.p_memsz);
      return false;
    }
    if (ph.p_offset + ph.p_filesz > image.size()) {
      std::fprintf(stderr, "segment file range outside ELF\n");
      return false;
    }
    for (uint64_t j = 0; j < ph.p_filesz; ++j) {
      load_word(dut, ph.p_paddr + j, image[ph.p_offset + j], 0x01);
    }
    for (uint64_t j = ph.p_filesz; j < ph.p_memsz; ++j) {
      load_word(dut, ph.p_paddr + j, 0, 0x01);
    }
  }
  return true;
}

bool load_raw(Vm5_soc* dut, const char* path, uint64_t addr) {
  std::ifstream f(path, std::ios::binary);
  if (!f) {
    std::fprintf(stderr, "cannot open %s\n", path);
    return false;
  }
  std::vector<uint8_t> image((std::istreambuf_iterator<char>(f)),
                             std::istreambuf_iterator<char>());
  if (!in_ram(addr, image.size())) {
    std::fprintf(stderr, "%s does not fit at 0x%llx (size 0x%zx)\n", path,
                 (unsigned long long)addr, image.size());
    return false;
  }
  for (size_t off = 0; off < image.size(); off += 8) {
    uint64_t data = 0;
    uint8_t strobe = 0;
    for (size_t i = 0; i < 8 && off + i < image.size(); ++i) {
      data |= (uint64_t)image[off + i] << (8 * i);
      strobe |= (uint8_t)(1u << i);
    }
    load_word(dut, addr + off, data, strobe);
  }
  return true;
}

}  // namespace

int main(int argc, char** argv) {
  const char* firmware = nullptr;
  const char* kernel = nullptr;
  const char* dtb = nullptr;
  const char* initrd = nullptr;
  const char* trace_path = nullptr;
  uint64_t trace_start_cycle = 0;
  uint64_t max_cycles = 500000000ull;

  for (int i = 1; i < argc; ++i) {
    if (std::strncmp(argv[i], "--firmware=", 11) == 0) firmware = argv[i] + 11;
    else if (std::strncmp(argv[i], "--kernel=", 9) == 0) kernel = argv[i] + 9;
    else if (std::strncmp(argv[i], "--dtb=", 6) == 0) dtb = argv[i] + 6;
    else if (std::strncmp(argv[i], "--initrd=", 9) == 0) initrd = argv[i] + 9;
    else if (std::strncmp(argv[i], "--trace=", 8) == 0) trace_path = argv[i] + 8;
    else if (std::strncmp(argv[i], "--trace-start=", 14) == 0)
      trace_start_cycle = std::strtoull(argv[i] + 14, nullptr, 0);
    else if (std::strncmp(argv[i], "--max-cycles=", 13) == 0) {
      max_cycles = std::strtoull(argv[i] + 13, nullptr, 0);
    } else {
      std::fprintf(stderr, "unknown option: %s\n", argv[i]);
      return 2;
    }
  }
  if (!firmware || !kernel || !dtb || !initrd) {
    std::fprintf(stderr,
                 "usage: %s --firmware=ELF --kernel=Image --dtb=DTB "
                 "--initrd=CPIO.GZ [--max-cycles=N] [--trace=FILE]\n",
                 argv[0]);
    return 2;
  }

  Verilated::commandArgs(argc, argv);
  auto* dut = new Vm5_soc;
  dut->clk_i = 0;
  dut->rst_ni = 0;
  dut->load_valid_i = 0;
  dut->load_addr_i = 0;
  dut->load_wdata_i = 0;
  dut->load_wstrb_i = 0;
  dut->uart_rx_valid_i = 0;
  dut->uart_rx_data_i = 0;

  if (!load_elf(dut, firmware) || !load_raw(dut, kernel, kKernelAddr) ||
      !load_raw(dut, dtb, kDtbAddr) || !load_raw(dut, initrd, kInitrdAddr)) {
    delete dut;
    return 2;
  }

  std::ofstream trace;
  if (trace_path) {
    trace.open(trace_path);
    if (!trace) {
      std::fprintf(stderr, "cannot open trace %s\n", trace_path);
      delete dut;
      return 2;
    }
  }

  dut->rst_ni = 1;
  tick(dut);

  const char* cmds[] = {
      "uname -a\n",
      "cat /proc/cpuinfo\n",
      "poweroff\n",
  };
  constexpr int kNumCmds = 3;

  std::string uart;
  bool prompt_seen = false;
  uint64_t prompt_cycle = 0;
  int cmd_idx = 0;
  std::string inject;
  size_t inject_pos = 0;
  uint64_t next_byte_cycle = 0;
  uint64_t next_cmd_cycle = 0;
  bool sent_poweroff = false;
  bool finisher_pass = false;
  bool finisher_fail = false;
  int traps_seen = 0;
  int drain = -1;
  bool done = false;
  uint64_t cycle = 0;
  auto start = std::chrono::steady_clock::now();

  const bool progress = std::getenv("M5_PROGRESS") != nullptr;
  uint64_t last_pc = 0;
  for (; cycle < max_cycles; ++cycle) {
    if (progress && (cycle % 10000000ull) == 0) {
      std::fprintf(stderr,
                   "[progress] cycle=%llu uart=%zu prompt=%d last_pc=0x%llx "
                   "commits=%llu redirects=%llu\n",
                   (unsigned long long)cycle, uart.size(),
                   prompt_seen ? 1 : 0, (unsigned long long)last_pc,
                   (unsigned long long)dut->perf_commits_o,
                   (unsigned long long)dut->perf_redirects_o);
      std::fflush(stderr);
    }
    if (!prompt_seen && uart.find("brian# ") != std::string::npos) {
      prompt_seen = true;
      prompt_cycle = cycle;
      next_cmd_cycle = cycle + 2000000ull;
    }

    if (prompt_seen && inject_pos >= inject.size() && cmd_idx < kNumCmds &&
        cycle >= next_cmd_cycle) {
      inject = cmds[cmd_idx];
      cmd_idx++;
      inject_pos = 0;
      next_byte_cycle = cycle;
      if (cmd_idx == kNumCmds) sent_poweroff = true;
    }

    if (inject_pos < inject.size() && cycle >= next_byte_cycle) {
      dut->uart_rx_valid_i = 1;
      dut->uart_rx_data_i = static_cast<uint8_t>(inject[inject_pos]);
      inject_pos++;
      next_byte_cycle = cycle + 1000000ull;
      if (inject_pos >= inject.size()) {
        next_cmd_cycle = cycle + 30000000ull;
      }
    }

    tick(dut);
    dut->uart_rx_valid_i = 0;

    if (dut->uart_tx_valid_o) {
      uart.push_back(static_cast<char>(dut->uart_tx_data_o));
    }
    if (dut->trace_valid_o) last_pc = dut->trace_pc_o;
    if (dut->trace_valid_o && trace.is_open() && cycle >= trace_start_cycle) {
      trace << "pc=0x" << std::hex << static_cast<uint64_t>(dut->trace_pc_o)
            << " instr=0x" << static_cast<uint64_t>(dut->trace_instr_o)
            << " rd=" << std::dec << static_cast<unsigned>(dut->trace_rd_o)
            << " wdata=0x" << std::hex << static_cast<uint64_t>(dut->trace_wdata_o)
            << " mem_we=" << std::dec << static_cast<unsigned>(dut->trace_mem_we_o)
            << " mem_addr=0x" << std::hex << static_cast<uint64_t>(dut->trace_mem_addr_o)
            << " mem_wdata=0x" << static_cast<uint64_t>(dut->trace_mem_wdata_o)
            << " exc=" << std::dec << static_cast<unsigned>(dut->trace_exception_o)
            << " priv=" << static_cast<unsigned>(dut->trace_priv_o) << "\n";
    }
    if (dut->trace2_valid_o && trace.is_open() && cycle >= trace_start_cycle) {
      trace << "pc=0x" << std::hex << static_cast<uint64_t>(dut->trace2_pc_o)
            << " instr=0x" << static_cast<uint64_t>(dut->trace2_instr_o)
            << " rd=" << std::dec << static_cast<unsigned>(dut->trace2_rd_o)
            << " wdata=0x" << std::hex << static_cast<uint64_t>(dut->trace2_wdata_o)
            << " mem_we=" << std::dec << static_cast<unsigned>(dut->trace2_mem_we_o)
            << " mem_addr=0x" << std::hex << static_cast<uint64_t>(dut->trace2_mem_addr_o)
            << " mem_wdata=0x" << static_cast<uint64_t>(dut->trace2_mem_wdata_o)
            << " exc=" << std::dec << static_cast<unsigned>(dut->trace2_exception_o)
            << " priv=" << static_cast<unsigned>(dut->trace2_priv_o) << "\n";
    }
    if (dut->trace_valid_o && dut->trace_exception_o) {
      traps_seen++;
    }

    if (dut->finisher_pass_o) {
      finisher_pass = true;
      if (drain < 0) drain = kDrainCycles;
    }
    if (dut->finisher_fail_o) {
      finisher_fail = true;
      if (drain < 0) drain = kDrainCycles;
    }
    if (drain > 0) {
      --drain;
      if (drain == 0) {
        done = true;
        break;
      }
    }
  }

  auto end = std::chrono::steady_clock::now();
  double seconds = std::chrono::duration<double>(end - start).count();

  std::printf("UART:\n%s\n", uart.c_str());
  std::printf("TRAPS: %d\n", traps_seen);
  std::printf("CYCLES: %llu\n", (unsigned long long)cycle);
  std::printf("BOOT_CYCLES: %llu\n", (unsigned long long)prompt_cycle);
  std::printf("WALL_SECONDS: %.2f\n", seconds);
  std::printf("PROMPT: %s\n", prompt_seen ? "yes" : "no");
  std::printf("FINISHER: %s\n",
              finisher_fail ? "fail" : (finisher_pass ? "pass" : "none"));
  std::printf("PERF cycles=%llu commits=%llu redirects=%llu recovery=%llu undo=%llu iqfull=%llu lsufull=%llu sqfull=%llu branches=%llu mispredicts=%llu\n",
              (unsigned long long)dut->perf_cycles_o,
              (unsigned long long)dut->perf_commits_o,
              (unsigned long long)dut->perf_redirects_o,
              (unsigned long long)dut->perf_recovery_cycles_o,
              (unsigned long long)dut->perf_undo_entries_o,
              (unsigned long long)dut->perf_iq_full_o,
              (unsigned long long)dut->perf_lsu_full_o,
              (unsigned long long)dut->perf_sq_full_o,
              (unsigned long long)dut->perf_branches_o,
              (unsigned long long)dut->perf_mispredicts_o);

  bool ok = prompt_seen && finisher_pass && !finisher_fail &&
            uart.find("Brian M4 Linux: initramfs ready") != std::string::npos &&
            uart.find("Linux (none)") != std::string::npos &&
            uart.find("processor") != std::string::npos &&
            uart.find("hart") != std::string::npos && sent_poweroff;
  if (done && !ok) {
    std::printf("FAIL: M4 acceptance strings or clean poweroff missing\n");
  } else if (!done) {
    std::printf("FAIL: timeout waiting for poweroff finisher\n");
    ok = false;
  } else {
    std::printf("PASS: M4 Linux initramfs, uname/cpuinfo, and poweroff\n");
  }

  delete dut;
  return ok ? 0 : 1;
}
