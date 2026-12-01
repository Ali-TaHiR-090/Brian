// M3 Verilator harness: load an ELF into 128 MiB behavioral RAM, run the
// in-order MMU/atomic core to tohost/finisher, or run xv6 with a scripted
// console command. Directed tests use traps intentionally, so exception
// pulses are reported but do not fail the run by themselves.
#include "Vm5_soc.h"
#include "verilated.h"
#ifdef M5_VCD
#include "verilated_vcd_c.h"
#endif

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
constexpr int kMaxCycles = 100000000;
uint64_t g_tohost = 0x0000000080001000ull;
constexpr int kDrainCycles = 4;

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
struct Elf64Shdr {
  uint32_t sh_name;
  uint32_t sh_type;
  uint64_t sh_flags;
  uint64_t sh_addr;
  uint64_t sh_offset;
  uint64_t sh_size;
  uint32_t sh_link;
  uint32_t sh_info;
  uint64_t sh_addralign;
  uint64_t sh_entsize;
};
struct Elf64Sym {
  uint32_t st_name;
  uint8_t st_info;
  uint8_t st_other;
  uint16_t st_shndx;
  uint64_t st_value;
  uint64_t st_size;
};
#pragma pack(pop)

uint64_t find_tohost_symbol(const std::vector<uint8_t>& image, const Elf64Ehdr& eh) {
  if (eh.e_shoff == 0 || eh.e_shnum == 0 || eh.e_shentsize < sizeof(Elf64Shdr)) {
    return 0;
  }
  if (eh.e_shoff + (uint64_t)eh.e_shnum * eh.e_shentsize > image.size()) {
    return 0;
  }
  for (int s = 0; s < eh.e_shnum; ++s) {
    Elf64Shdr sh;
    std::memcpy(&sh, image.data() + eh.e_shoff + (uint64_t)s * eh.e_shentsize,
                sizeof(sh));
    if (sh.sh_type != 2 || sh.sh_entsize < sizeof(Elf64Sym) ||
        sh.sh_link >= eh.e_shnum) {
      continue;
    }
    Elf64Shdr strsh;
    std::memcpy(&strsh,
                image.data() + eh.e_shoff + (uint64_t)sh.sh_link * eh.e_shentsize,
                sizeof(strsh));
    if (strsh.sh_offset + strsh.sh_size > image.size() ||
        sh.sh_offset + sh.sh_size > image.size()) {
      continue;
    }
    const char* strtab = reinterpret_cast<const char*>(image.data() + strsh.sh_offset);
    uint64_t n = sh.sh_size / sh.sh_entsize;
    for (uint64_t k = 0; k < n; ++k) {
      Elf64Sym sym;
      std::memcpy(&sym, image.data() + sh.sh_offset + k * sh.sh_entsize,
                  sizeof(sym));
      if (sym.st_name < strsh.sh_size &&
          std::strcmp(strtab + sym.st_name, "tohost") == 0) {
        return sym.st_value;
      }
    }
  }
  return 0;
}

struct Loader {
  Vm5_soc* dut;
  Loader(Vm5_soc* d) : dut(d) {}

  void tick() {
    dut->clk_i = 0;
    dut->eval();
    dut->clk_i = 1;
    dut->eval();
  }

  void write8(uint64_t addr, uint64_t data, uint8_t strobe) {
    dut->load_valid_i = 1;
    dut->load_addr_i = addr;
    dut->load_wdata_i = data;
    dut->load_wstrb_i = strobe;
    tick();
    dut->load_valid_i = 0;
  }
};

bool in_ram(uint64_t addr, uint64_t size) {
  return addr >= kRamBase && (addr + size) <= (kRamBase + kRamBytes);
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

  uint64_t tohost = find_tohost_symbol(image, eh);
  if (tohost != 0) {
    g_tohost = tohost;
  }

  Loader loader(dut);
  for (int i = 0; i < eh.e_phnum; ++i) {
    Elf64Phdr ph;
    std::memcpy(&ph, image.data() + eh.e_phoff + (uint64_t)i * eh.e_phentsize,
                sizeof(ph));
    if (ph.p_type != 1) continue;  // PT_LOAD
    if (!in_ram(ph.p_paddr, ph.p_memsz)) {
      std::fprintf(stderr, "segment outside M1 RAM: paddr=0x%llx memsz=0x%llx\n",
                   (unsigned long long)ph.p_paddr,
                   (unsigned long long)ph.p_memsz);
      return false;
    }
    if (ph.p_offset + ph.p_filesz > image.size()) {
      std::fprintf(stderr, "segment file range outside ELF\n");
      return false;
    }
    for (uint64_t j = 0; j < ph.p_filesz; ++j) {
      loader.write8(ph.p_paddr + j, image[ph.p_offset + j], 0x01);
    }
    for (uint64_t j = ph.p_filesz; j < ph.p_memsz; ++j) {
      loader.write8(ph.p_paddr + j, 0, 0x01);
    }
  }
  return true;
}

}  // namespace

int main(int argc, char** argv) {
  if (argc < 2) {
    std::fprintf(stderr,
                 "usage: %s <elf> [trace-file] [--uart-rx=HEX] [--uart-rx-cycle=N]\n",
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

  int rx_byte = -1;
  int rx_cycle = 10000;
  bool xv6_mode = false;
  bool user_trace = false;
  int argi = 2;
  bool trace_requested = false;
  if (argc >= 3 && std::strncmp(argv[2], "--", 2) != 0) {
    trace_requested = true;
    argi = 3;
  }
  for (; argi < argc; ++argi) {
    if (std::strncmp(argv[argi], "--uart-rx=", 10) == 0) {
      rx_byte = static_cast<int>(std::strtoul(argv[argi] + 10, nullptr, 0));
    } else if (std::strncmp(argv[argi], "--uart-rx-cycle=", 16) == 0) {
      rx_cycle = static_cast<int>(std::strtoul(argv[argi] + 16, nullptr, 0));
    } else if (std::strcmp(argv[argi], "--xv6") == 0) {
      xv6_mode = true;
    } else if (std::strcmp(argv[argi], "--user-trace") == 0) {
      user_trace = true;
    } else {
      std::fprintf(stderr, "unknown option: %s\n", argv[argi]);
      delete dut;
      return 2;
    }
  }

  if (!load_elf(dut, argv[1])) {
    delete dut;
    return 2;
  }

  std::ofstream trace;
  if (trace_requested) {
    trace.open(argv[2]);
    if (!trace) {
      std::fprintf(stderr, "cannot open trace file %s\n", argv[2]);
      delete dut;
      return 2;
    }
    trace << "# tohost=0x" << std::hex << g_tohost << std::dec << "\n";
  }

  auto tick = [&]() {
    dut->clk_i = 0;
    dut->eval();
    dut->clk_i = 1;
    dut->eval();
  };

#ifdef M5_VCD
  Verilated::traceEverOn(true);
  VerilatedVcdC* vcd = new VerilatedVcdC;
  dut->trace(vcd, 99);
  vcd->open("/tmp/m5_dbg.vcd");
#endif
  const char* max_env = std::getenv("M5_MAX_CYCLES");
  const int run_cycles = max_env ? std::atoi(max_env) : kMaxCycles;
  const bool progress = std::getenv("M5_PROGRESS") != nullptr;
  uint64_t last_pc = 0;
  dut->rst_ni = 1;
  tick();

  std::string uart;
  std::string inject;
  size_t inject_pos = 0;
  int inject_cycle = -1;
  bool tohost_seen = false;
  bool finisher_pass = false;
  bool finisher_fail = false;
  int traps_seen = 0;
  uint64_t tohost_value = 0;
  bool trace_stopped = false;
  int drain = -1;

  for (int cycle = 0; cycle < run_cycles; ++cycle) {
    if (progress && (cycle % 10000000) == 0) {
      std::fprintf(stderr, "[progress] cycle=%d uart=%zu last_pc=0x%llx commits=%llu\n",
                   cycle, uart.size(), (unsigned long long)last_pc,
                   (unsigned long long)dut->perf_commits_o);
      std::fflush(stderr);
    }
    if (xv6_mode && inject_cycle < 0 && uart.find("$") != std::string::npos) {
      inject = "ls\n";
      inject_pos = 0;
      inject_cycle = cycle + 2000000;
    }
    if (inject_pos < inject.size() && cycle == inject_cycle) {
      dut->uart_rx_valid_i = 1;
      dut->uart_rx_data_i = static_cast<uint8_t>(inject[inject_pos]);
      inject_pos++;
      inject_cycle = cycle + 2000000;
    } else if (rx_byte >= 0 && cycle == rx_cycle) {
      dut->uart_rx_valid_i = 1;
      dut->uart_rx_data_i = static_cast<uint8_t>(rx_byte);
    }
    tick();
#ifdef M5_VCD
    vcd->dump(cycle * 10);
#endif
    dut->uart_rx_valid_i = 0;

    if (dut->uart_tx_valid_o) {
      uart.push_back(static_cast<char>(dut->uart_tx_data_o));
    }

    if (dut->trace_valid_o) last_pc = dut->trace_pc_o;
    if (dut->trace_valid_o) {
      if (trace && !trace_stopped && (!user_trace || dut->trace_pc_o < 0x80000000ull)) {
        trace << "pc=0x" << std::hex << static_cast<uint64_t>(dut->trace_pc_o)
              << " instr=0x" << static_cast<uint64_t>(dut->trace_instr_o)
              << " rd=" << std::dec << static_cast<unsigned>(dut->trace_rd_o)
              << " wdata=0x" << std::hex << static_cast<uint64_t>(dut->trace_wdata_o)
              << " mem_we=" << std::dec << static_cast<unsigned>(dut->trace_mem_we_o)
              << " mem_re=" << static_cast<unsigned>(dut->trace_mem_re_o)
              << " mem_addr=0x" << std::hex << static_cast<uint64_t>(dut->trace_mem_addr_o)
              << " mem_wdata=0x" << static_cast<uint64_t>(dut->trace_mem_wdata_o)
              << " mem_rdata=0x" << static_cast<uint64_t>(dut->trace_mem_rdata_o)
              << " exc=" << std::dec << static_cast<unsigned>(dut->trace_exception_o)
              << " priv=" << static_cast<unsigned>(dut->trace_priv_o) << "\n";
      }
      if (dut->trace_exception_o) traps_seen++;
      if (dut->trace_mem_we_o && dut->trace_mem_addr_o == g_tohost &&
          !tohost_seen) {
        tohost_seen = true;
        tohost_value = dut->trace_mem_wdata_o;
        trace_stopped = true;
        drain = kDrainCycles;
      }
    }
    if (dut->trace2_valid_o) {
      if (trace && !trace_stopped && (!user_trace || dut->trace_pc_o < 0x80000000ull)) {
        trace << "pc=0x" << std::hex << static_cast<uint64_t>(dut->trace2_pc_o)
              << " instr=0x" << static_cast<uint64_t>(dut->trace2_instr_o)
              << " rd=" << std::dec << static_cast<unsigned>(dut->trace2_rd_o)
              << " wdata=0x" << std::hex << static_cast<uint64_t>(dut->trace2_wdata_o)
              << " mem_we=" << std::dec << static_cast<unsigned>(dut->trace2_mem_we_o)
              << " mem_re=" << static_cast<unsigned>(dut->trace2_mem_re_o)
              << " mem_addr=0x" << std::hex << static_cast<uint64_t>(dut->trace2_mem_addr_o)
              << " mem_wdata=0x" << static_cast<uint64_t>(dut->trace2_mem_wdata_o)
              << " mem_rdata=0x" << static_cast<uint64_t>(dut->trace2_mem_rdata_o)
              << " exc=" << std::dec << static_cast<unsigned>(dut->trace2_exception_o)
              << " priv=" << static_cast<unsigned>(dut->trace2_priv_o) << "\n";
      }
      if (dut->trace2_mem_we_o && dut->trace2_mem_addr_o == g_tohost &&
          !tohost_seen) {
        tohost_seen = true;
        tohost_value = dut->trace2_mem_wdata_o;
        trace_stopped = true;
        drain = kDrainCycles;
      }
    }

    if (dut->finisher_pass_o) {
      finisher_pass = true;
      trace_stopped = true;
      if (drain < 0) drain = kDrainCycles;
    }
    if (dut->finisher_fail_o) {
      finisher_fail = true;
      trace_stopped = true;
      if (drain < 0) drain = kDrainCycles;
    }

    if (drain > 0) {
      --drain;
      if (drain == 0) break;
    }
    if (drain == 0) break;
  }

  std::printf("UART: ");
  for (char c : uart) {
    if (c == '\n') std::printf("\\n");
    else if (c == '\r') std::printf("\\r");
    else std::putchar(c);
  }
  std::printf("\n");
  std::printf("TRAPS: %d\n", traps_seen);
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

  bool ok = false;
  if (xv6_mode) {
    ok = uart.find("$") != std::string::npos &&
         uart.find("README") != std::string::npos;
    if (!ok) std::printf("FAIL: xv6 transcript did not reach shell/ls\n");
    else std::printf("PASS: xv6 transcript\n");
  } else if (finisher_fail) {
    std::printf("FAIL: finisher reported failure\n");
  } else if (finisher_pass) {
    std::printf("PASS: finisher\n");
    ok = true;
  } else if (tohost_seen) {
    if (tohost_value == 1) {
      std::printf("PASS: tohost\n");
      ok = true;
    } else {
      std::printf("FAIL: tohost value=0x%llx\n",
                  (unsigned long long)tohost_value);
    }
  } else {
    std::printf("FAIL: timeout waiting for tohost or finisher\n");
  }

#ifdef M5_VCD
  vcd->close();
  delete vcd;
#endif
  delete dut;
  return ok ? 0 : 1;
}
