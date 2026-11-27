# ISA test harness (M1/M2)

The M1 manifest is `rv64ui_p_tests.txt`: 54 RV64I tests from riscv-tests.
The M2 multiply/divide manifest is `rv64um_p_tests.txt`: 13 RV64M tests.
The M3 atomic manifest is `rv64ua_p_tests.txt`: 18 AMO tests and `lrsc`.

Pinned sources (shallow, outside this repository per Q-19):

```text
riscv-tests: 3df703cd52d5f0d8224e3c50bf03c6cb70efff98
env:         6de71edb142be36319e380ce782c3d1830c65d68
path:        ~/Miscellaneous/brian-tools/riscv-tests
```

The runner refuses a different revision. To prepare the checkout:

```text
git clone --depth 1 https://github.com/riscv-software-src/riscv-tests.git \
  ~/Miscellaneous/brian-tools/riscv-tests
git -C ~/Miscellaneous/brian-tools/riscv-tests submodule update --init --depth 1
```

Each test is compiled with:

```text
riscv64-elf-gcc -march=rv64ima_zicsr_zifencei -mabi=lp64 \
  -static -mcmodel=medany -fvisibility=hidden -nostdlib -nostartfiles \
  -I<env/p> -I<isa/macros/scalar> -T<env/p/link.ld>
```

The same ELF is run on Spike (`--isa=rv64ima_zicsr_zifencei_zicclsm`) and on
the M1 core. The core trace and Spike commit log are compared by
`scripts/compare_trace.py` through `make test-isa`.

Notes:

- Spike's `zicclsm` is enabled only to turn on its misaligned-access path; the
  core executes no Zicclsm instructions.
- The core trace stops at the first committed store to the ELF's `tohost`
  symbol. Spike's post-`tohost` loop is truncated by the comparator.
- The p-tests enter U-mode after MRET; M1 does not model privilege and uses
  ECALL cause 8 to match the test trap vector. M2 implements privilege
  correctly and is exercised by the directed M2 tests instead.
- M2 runs the RV64M tests on `core_m2` with the same comparator
  (`make test-um`).
- M3 runs 18 AMO Spike diffs and a functional `lrsc` pass (`make test-m3`);
  `ma_data` is omitted from the M3 RV64I subset because M3 intentionally traps
  misaligned accesses.

`make test-isa` is the gate; transient ELFs/logs live under `build/isa/` and
are not committed. The M1 report records the summary and revisions.
