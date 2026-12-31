# RB39 ScrollView implementation plan
Allium: `docs/requirements/scrollview.allium`

A Ruby-owned off-screen Buffer and explicit ScrollViewState offsets provide a viewport. Rendering uses the existing set_cell seam, not Rust type sharing. The initial API is explicit render(target, area, state); scrollbar decoration is not included. Preserve the upstream concepts of content dimensions and two-axis offset, without claiming complete API parity.

1. Add public-entrypoint tests for content/style copying, offset clamping, empty views, nonzero-origin clipping and real Frame integration. Observe missing-constant failures.
2. Add ScrollViewState and ScrollView, exporting through ratatui/tui_widgets. Validate dimensions; constrain offsets using viewport size; copy visible cells only.
3. Run the gem suite, RBS validation and strict packaging on this instance. Inspect diff and review before reporting complete.

Risk coverage: valid/invalid dimensions; scroll ordering/clamping; no external I/O; viewport boundary and independent state; O(visible cells) copies; observable Buffer/terminal output; public require plus real Frame test.
