# M3 directed tests

- `mmu_test.S`: M-mode setup and S-mode Sv39 checks for 4K/2M/1G mappings,
  hardware A/D, SUM, MXR, non-canonical faults, and SFENCE.VMA TLB remapping.
- `atomic_test.S`: SC-without-reservation, LR/SC success, store invalidation,
  AMO read-modify-write, and misaligned-atomic trapping.

Both use the M1 bare-metal linker and write the finisher. Run with
`make test-m3`; the xv6 build is in `sw/xv6/` and `scripts/build_xv6.sh`.
