# <module_name>

## Purpose

One paragraph. What problem does this module solve in the pipeline or platform?

## Interface

| Port | Direction | Width | Meaning |
|---|---|---:|---|
| | | | |

State the handshake rule (valid/ready or valid/busy), reset convention, and
clock domain. Note any port that must stay stable during backpressure.

## Timing

Latency, throughput, and when backpressure is asserted. State whether a
response can arrive after a flush and how it is discarded.

## Invariants

List the properties covered by assertions, with IDs that match the assertion
file. Include at least one property for each item in architecture section 7.11
that applies.

## State and reset

Which fields reset, which arrays do not, and why. Note any field that is
undefined until first write.

## Tests

Exact bench names and commands. State what each test proves and its timeout.

## Known limitations

Anything not implemented or intentionally simplified. Link the limitation in
the architecture document.

## References

Spec chapters, ADR numbers, and design documents. Cite ideas; do not copy code.
