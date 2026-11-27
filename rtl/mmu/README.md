# M3 Sv39 translation unit

`mmu.sv` is the reference-core translation unit used by `core_m3`:

- Bare mode when `satp.MODE` is not Sv39 or privilege is M.
- Sv39 three-level walk with 4K, 2M, and 1G leaves; non-canonical VA faults.
- R/W/X/U permissions with SUM and MXR.
- Hardware A/D updates, including a store that hits a non-dirty TLB entry.
- 16-entry fully associative TLB per instance with ASID/global tags.
- `SFENCE.VMA` and `satp` writes invalidate translation state.
- PMP checks on page-table reads and A/D writes.

The walker uses three combinational page-table read ports per channel and has
two independent launch paths, one for fetch and one for data/atomics. It is a
functional reference, not final memory timing. See [ADR 0011](../../docs/adr/0011-m3-mmu-atomics-and-xv6.md)
and the [M3 report](../../docs/reports/m3/README.md).
