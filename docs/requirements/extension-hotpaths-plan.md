# RB52 equal-output hot path plan
Baseline on neb Ruby4.0.1 ate05a15e: 80x12 area with1000 logical rows, same complete output: styled textarea70.17us/252 allocations/42 set_cell+11 set_string; ScrollView802.44us/3856 allocations/960 set_cell. Compare immutable per-frame outputs including cell styles/diff metadata, not only text lines. Reuse existing Frame/Buffer set_string for contiguous same-style single-cell runs; no new native method until this proves inadequate. Preserve wide/skip/forced-width behavior through fallback, clip to both target and viewport. Test styled changes, nonzero origin, partial-wide edge, metadata before optimizing; rerun benchmark with same Ruby and exact revision. No publication without regression and review.

Result: Ruby run-batching was rejected. Equal output passed but ScrollView worsened 802.44→1169.75us and allocations3856→6785 while set_cell960→set_string12. Do not keep slower production code or promise faster rendering from fewer FFI calls. Source reverted; a native bounded copy primitive requires a separate contract/TDD and API safety review.

Native bounded-copy slice: source and target are existing core TypedData objects in the same ratatui-rb shared object; no cross-gem native pointers. Expose `Buffer#copy_viewport_to(target, area, offset_x, offset_y)` with call-scoped Frame generation check, preflight type/position/forced-width/geometry before any write, and source content snapshot to avoid RefCell aliasing if target is source. Full Cell clone retains styles and diff options. Use a single dispatch from ScrollView#render; keep the Ruby path until the native parity and boundary red-green matrix passes. Measure equal complete cell output and real Frame latency/allocations, not only line text. Coordinate scanner/RBS and core version bump in next distinct release.

Native copy result (2027-01-02, neb Ruby 4.0.1, c720cbc against this change, three alternating runs, `benchmark/extension_hotpaths.rb`, times include reading `Terminal#lines`):

| path | before | after |
|---|---|---|
| ScrollView 80x12 | 785-918us, 3856 allocations, 960 set_cell | 21-24us, 19 allocations, 1 copy_viewport_to |
| TextArea cursor line style | 64-70us, 252 allocations, 42 set_cell + 11 set_string | 34-38us, 40 allocations, 12 set_string |

Differences from the slice above: the copy clips to the target instead of rejecting, as `native-copy` asks, and clones the source only when it is also the target, since otherwise the borrows cannot alias. The styled TextArea row is drawn as at most three runs (before, in and after the selection). Equality is checked against the former cell by cell copy for 2700 positions, sizes and offsets.

Needs core 0.6.4 (`ratatui-tui-widgets` 0.1.2 requires it). The image and tachyonfx 0.1.2 binaries (0.1.1 with the author corrected, never published) are verified against core 0.6.4, which tachyonfx needs for its bulk colors.

Bulk colors and encoding without the GVL (2027-01-02, neb Ruby 4.0.1, `benchmark/extension_native_hotpaths.rb`, one run before and one after):

| path | before | after |
|---|---|---|
| FadeTo 80x24 | 5093us, 32744 allocations | 42us, 2 allocations |
| Sixel encode 1000x1000, longest pause of another thread | 91.8ms of 90.8ms | 7.3ms of 83.9ms |
| Kitty encode 1000x1000, longest pause of another thread | 30.5ms of 29.6ms | 10.1ms of 24.1ms |

FadeTo reads and writes the target once through `foregrounds` and `set_foregrounds`; the former per cell result is the oracle in its spec. The pause that is left is the Ruby side of ProtocolImage, which parses the packet and builds the cells.

Incremental TextArea layout (2027-01-02, neb Ruby 4.0.1, `benchmark/extension_editor_typing.rb`, 80x12, cursor at the end of the document). One sample types a character, deletes it and places the cursor after each; no painting. tlruby is the editor at 06492cf; its undo grouping and word wrapping differ, so the columns are not equal work.

| document | before | after | tlruby |
|---|---|---|---|
| ASCII, 1 line | 52us | 13us | 33us |
| ASCII, 1000 lines | 51833us, 263601 allocations | 62us, 175 allocations | 181us, 246 allocations |
| CJK, 1 line | 133us | 140us | 59us |
| CJK, 1000 lines | 58193us | 212us | 226us |
| 420 character lines, 1000 lines | 447470us | 87us | 758us |

The layout used to wrap every line above the cursor again on each key. It now keeps the rows of unchanged lines, and splits printable ASCII without measuring each grapheme. Seeded random edits compare rows and cursor column with a fresh layout after each step.

Undo history and Korean lines (same day, same benchmark):

| | before | after | tlruby |
|---|---|---|---|
| resident memory added by 3000 edits of 1000 lines | 25MB | 6MB | |
| CJK, 1 line | 140us | 17us | 57us |
| CJK, 1000 lines | 212us | 56us | 233us |

An undo step keeps the lines its edit replaced. Reading `lines` lets the caller change them, so it turns the steps into whole documents once, and edits after it keep whole documents as before. Lines of printable ASCII, Hangul syllables, ideographs and kana are cut at every character instead of scanned for graphemes. The history itself still has no limit. `String#count` with the same ranges was rejected: it took 2.5ms per key.

The memory figures above come from `benchmark/extension_editor_history.rb`.

Redrawing unchanged widgets (2027-01-02, neb Ruby 4.0.1, `benchmark/extension_widgets.rb`, one render into an 80x24 buffer):

| widget | before | after |
|---|---|---|
| BigText, full pixels | 438us, 1335 allocations | 59us, 105 |
| BigText, sextants | 163us, 343 | 27us, 65 |
| Equalizer, 40 bands | 411us, 1537 | 134us, 74 |
| Popup, 15 ASCII lines | 854us, 1632 | 90us, 30 |
| Popup, 15 Korean lines | 707us, 1182 | 86us, 30 |
| QRCode | 394us, 1126 | 10us, 2 |
| TreeView, 10100 open rows | 2477us, 20459 | 42us, 56 |

Each widget keeps what it derived from its input: glyph rows, the measured body, the drawn matrix, the open rows. 2040 seeded renders over a filled buffer gave the same cells and the same errors with the old and the new code. BoxChar, Card, TextPrompt, ListPicker, Button and Spinner take 35us or less and were left alone.

Whole frames against tlruby (2027-01-02, neb Ruby 4.0.1, `benchmark/extension_editor_drawing.rb`): type a character at the end of 1000 lines, draw 100x40, delete it, draw again. The benchmark fails unless every cell of both screens is equal before and after the run. tlruby is its editor at 06492cf painted with one `set_string` per row, not its whole application.

| document | TextArea before | TextArea after | tlruby |
|---|---|---|---|
| ASCII | not measured | 265us, 283 allocations | 670us, 586 |
| Korean | 2560us, 5232 | 375us, 271 | 790us, 691 |

Painting measured every grapheme of rows that the layout had already cut to the width. Plain rows that fit are now painted as they are, and word wrapping of plain Korean lines went from 76us to 16us per key pair. The core calls that tlruby makes most often cost 0.1 to 0.3us each and were left alone.

Rejected: after `lines` was read, copying only the changed middle of the document for each undo step (shared head and tail found by halving) cut an edit from 124us to 80us but raised the memory of 3000 edits from 20MB to 36-40MB. Callers that only read the document should use `text`, which keeps the cheap path.

Drawing an encoded image (2027-01-02, neb Ruby 4.0.1, `benchmark/extension_native_hotpaths.rb`): a 40x20 Kitty image went from 108us to 14us and a Sixel image from 110us to 15us, from 800 native calls to one. Every packet cell whose symbol holds an escape sequence has a forced width of one, and `copy_viewport_to` now goes by a forced width instead of measuring the symbol.

Small fades (ratatui-tachyonfx 0.1.3): FadeTo filled a scratch buffer of 1000 columns whatever the area was, so one cell took as long as 120. tlruby fades an arriving answer a few cells at a time. The buffer now has as many columns as there are cells, up to 1000. ratatui-image takes the same version without a change, since one tag names the binaries of both.
