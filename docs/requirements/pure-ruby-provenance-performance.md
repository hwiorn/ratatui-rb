# Pure Ruby extension provenance and performance audit

## Scope and evidence limits
The four pure Ruby gems are scoped reimplementations, not source-equivalent bindings. Correctness specs do not establish full upstream parity or adoption value. Spinner frame data, BigText font8x8 and BoxChar art have their own provenance; runtime algorithms are Ruby. image/tachyonfx link actual upstream Rust but expose subsets.

## Observed semantic difference
At 80 cells, `line 0: ` + `abcdef ` repeated15 wraps differently: textarea default character slicing splits `abcdef`; tlruby Editor wraps at word boundaries. Such output-mismatched runs are excluded from performance comparison. Unicode grapheme/display-width equivalence is not established.

## Reproducible measurements
Scripts: benchmark/extension_editor_baseline.rb and extension_editor_compare.rb. Runtime on existing neb instance; tlruby source snapshot06492cf41fd2ed05e48aa86b852753bea932cc5b, read-only copy. No local application source changed.

Ruby3.1.2 unchanged layout+cursor baseline, 5 samples after warmup:
- 1 line:26.76us/261alloc → cached0.98us/1alloc
- 100 lines:2687.76us/25587alloc →2.88us/1alloc
- 1000 lines:30488.38us/257787alloc →18.94us/1alloc
These isolate internal layout, not render/FPS.

Same Ruby4.0.1, published core0.6.1, 80x12 viewport, short ASCII rows, cursor at start; scripts assert identical visible rows/cursor before timing. Five samples:
| logical rows | textarea median us (alloc) | tlruby median us (alloc) |
|---|---:|---:|
|1|0.855 (2)|0.265 (1)|
|100|2.798 (2)|41.167 (69)|
|1000|35.554 (2)|41.865 (69)|
No universal winner: tlruby remains faster for one line. These are warm unchanged first-page layout only, not cold layout, edited/streaming state, CJK, selection, painting, terminal I/O or peak memory. Raw JSON /tmp/extension-editor-{baseline-ruby31,cached-ruby31,compare}.json on neb.

## Mechanism
Textarea previously recomputed every row in both render and cursor_position. A one-entry cache compares immutable owned text snapshots with exposed mutable lines and width/wrap keys; it preserves external mutations but retains O(document text) comparison cost. Cache miss remains full-document work. Character slicing's repeated prefix sum was removed in favor of a running offset. Further per-line invalidation/visible-only layout requires correctness fixtures and measured workload justification.

## Still required before claiming tlruby adoption
Cold/edited/scroll/CJK equal-output comparisons; full grapheme/display-cell behavior matrix against pinned upstream; editing/undo and final Frame costs; allocation/FFI-call counters; native-vs-Ruby hot-path decision only after evidence. No recommendation to replace tlruby yet.

An exploratory cold probe was rejected as a head-to-head result: tlruby construction places its cursor at the end, so the probe included O(rows) public navigation while textarea started at the beginning. Different setup work must not be attributed to renderer speed. Cold measurements will start only after equivalent state is established.

## Equal-output Frame painting
Ruby4.0.1, same published core0.6.1, 1000 short ASCII lines, 80x12, cursor at start, 5 warmed samples of100frames, real Terminal.test Frame, no terminal I/O. `benchmark/extension_editor_frame.rb` asserts final buffer rows match. tlruby adapter converts `Editor#window` rows to the same Frame via set_string, not tlruby's entire application rendering pipeline.

Before visible-row iteration: textarea181us/17alloc vs adapter66.67us/83alloc. After removing the full-document render loop: textarea51.93us/16alloc vs adapter64.72us/83alloc. Reported as a narrow measured improvement, not app FPS or universal superiority. Raw JSON `/tmp/extension-editor-frame.json` and `...-visible.json` on neb. Still no cold/edited/CJK parity conclusion.
