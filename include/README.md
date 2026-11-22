# include/

`core_pkg.sv` is the single shared package for address-map constants,
16550 register offsets/status bits, and model parameters used by the M0
harness. It contains no sequential logic and no macros. Constants are added
only when a model or the core uses them; unused declarations are not kept.

The final architecture will add shared request/response and commit-trace
types here. One package, documented names, no macro soup.
