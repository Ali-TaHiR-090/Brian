# M2 CSR file

`csr_m2.sv` implements the M/S CSR state needed by the M2 reference core:

- `mstatus`, `misa`, `medeleg`, `mideleg`, `mie`, `mtvec`, `mcounteren`,
  `menvcfg`, `mscratch`, `mepc`, `mcause`, `mtval`, `mip`, `pmpcfg0/1`,
  `pmpaddr0-7`, `mcycle`, `minstret`, and ID CSRs.
- `sstatus`, `sie`, `stvec`, `scounteren`, `sscratch`, `sepc`, `scause`,
  `stval`, `sip`, and `satp` (storage only at M2).
- Unprivileged `cycle`, `time`, and `instret` gated by
  `mcounteren`/`scounteren`.
- CSR privilege/legality checks, delegation, interrupt priority, trap entry
  and vector selection, `mret`/`sret` privilege changes, and PMP CSR sticky
  lock bits.

`time` reads the platform `mtime_i`. `satp` is storage only; translation is M3.

The M1 core uses `../in_order/csr_file.sv` instead. Tests are the M2 directed
suite and the M1 regression; see `docs/reports/m2/README.md`.
