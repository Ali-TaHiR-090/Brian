# Third-party components

This repository does not vendor third-party source by default. This file is
the manifest required by the repository standards.

| Component | Use | Distribution | License |
|---|---|---|---|
| Solderpad Hardware License 2.1 | Project license (with Apache-2.0) | `LICENSE`, `LICENSE-APACHE` | Apache-2.0 WITH SHL-2.1 |
| Verilator | Build/lint/simulation tool | Not distributed | LGPL-3.0-or-later / Artistic-2.0 (tool) |
| Spike (`riscv-isa-sim`) | Architectural golden model; built outside the repo | Not distributed | BSD-3-Clause (verify exact revision before any redistribution) |
| QEMU | Platform/Linux reference; not distributed | Not distributed | GPL-2.0-or-later (tool) |
| Lima | Linux VM host tool; not distributed | Not distributed | Apache-2.0 (tool) |
| `riscv64-elf` GCC toolchain | Bare-metal firmware/ISA tests; not distributed | Not distributed | GPL-family toolchain (tool) |
| musl-cross-make toolchain | Linux userspace toolchain built in the VM; not distributed | Not distributed | GPL-family toolchain + MIT musl (toolchain) |
| xv6-riscv | Stock test OS; fetched as a pinned source, not vendored | Not distributed | MIT (verify pinned revision) |
| Linux kernel / BusyBox / musl | Boot images built from pinned sources, not vendored | Not distributed | GPL-2.0 / GPL-2.0 / MIT (verify pinned revisions) |
| Reference core descriptions (BOOM/SonicBOOM, CVA6, Ibex, Rocket, XiangShan) | Conceptual study only; shallow local clones outside the repo | Not distributed | Their respective licenses; no code copied |

Rules:

- No copied RTL or vendor code without a license review and a manifest entry.
- Tool source/build trees stay outside the repository or under ignored build
  directories. Only source we write and small configs are committed.
- If a patch to a third-party tree is ever required, it is kept minimal,
  documented here, and checked against that project's license.
- Before any release, re-verify the exact licenses and revisions of every
  distributed artifact. This table is a working manifest, not legal advice.
