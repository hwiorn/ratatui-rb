# RB42 rendering bridge plan
Allium: `docs/requirements/image-cell-metadata.allium`

Extend immutable core Cell with diff option value setter/readers (none, skip,
always, forced width); no native pointers are shared. Native image gem exports
JSON grid with symbols, RGB style fields and diff metadata plus upstream Kitty
cleanup bytes. Ruby ProtocolImage builds core Cells and writes through the
existing Frame seam. Requires explicit caller cleanup; no terminal I/O in
constructors/destructors. Static geometry only; resizing requires reconstruction.

TDD: missing core method failures, invalid width/option cases and immutable
style preservation, rebuild core, native JSON tests, then real Frame roundtrip
and renderer rejection atomicity. Full core and all gem suites follow. Linux
TestBackend can validate metadata, but real Kitty/Sixel terminal visual testing
remains a separate unverified requirement; do not claim visual compatibility.
