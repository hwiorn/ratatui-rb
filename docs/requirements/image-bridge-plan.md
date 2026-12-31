# RB42 initial encoder slice
Allium: `docs/requirements/image-bridge.allium`

Use ratatui-image with default features disabled plus image PNG/JPEG codecs.
Expose encoding only: explicit protocol and dimensions; no auto queries, I/O or
unsafe automatic copying of protocol cells into core Frame. Kitty cells also
need color/diff metadata and image lifetime cleanup; the initial symbol export
is diagnostic and is not a complete terminal display integration. This slice
must remain incomplete on the board until that metadata seam is designed and
verified. Sixel payload can be returned for authorized caller-managed output.

TDD: require fails before implementation, PNG encoding through both actual
protocols, format/size validation and no stdout. Build one job on neb instance;
verify separate gem packaging and measure actual .so size.

Follow-up: image-cell-metadata-plan.md adds explicit ProtocolImage rendering
and cleanup values. Real terminal visual acceptance remains unverified.
