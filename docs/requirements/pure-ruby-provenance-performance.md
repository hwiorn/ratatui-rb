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

## Historical differential fixtures before RB50 (not upstream certification)
`benchmark/extension_editor_semantics.rb`, same Ruby4.0.1/core and 20x6 viewport, cursor moved to document start via public APIs. Raw `/tmp/extension-editor-semantics.json`.

| fixture | layout identical | right/delete identical |
|---|---|---|
|short ASCII|yes|yes|
|long ASCII|no (word vs character wrapping)|yes for tested first character|
|Korean/CJK|no (display cells vs characters)|yes for tested first character|
|combining accents|no|no: textarea moves1 codepoint; tlruby moves2 to end of grapheme|
|ZWJ emoji|no|no: textarea moves1 codepoint; tlruby moves3 to end of cluster|

Do not replace tlruby Editor with this textarea on the basis of current benchmarks. Unicode editing and wrapping are a correctness workstream (RB50), not an optimization to conceal behind ASCII numbers.

## Initial provenance/feature matrix
| gem/surface | implementation provenance | current assurance | known gap |
|---|---|---|---|
|spinner|Ruby sequences/state with upstream-inspired styles|local fixture/frame tests|no exhaustive upstream traceability|
|textarea|independent Ruby model/rendering, not linked Rust editor|scoped regression tests|grapheme editing, display-cell layout parity not met|
|base widgets|Ruby algorithms; font8x8 bitmap/BoxChar art with notices|scoped rendering/bounds tests|not full upstream widget API|
|Prompt/ScrollView|original minimal Ruby implementations of concepts|explicit paired contracts|no upstream feature parity|
|QRCode|rqrcode2.2 actual encoder, original renderer|reference matrix and bounds assertions|not upstream tui-qrcode API|
|interact|Ruby identity/focus/mouse and minimal controls|scoped state-machine tests|not full original component system|
|image/tachyonfx|actual pinned upstream Rust via values|subset bridge tests|not full upstream API; synchronous image GVL remains|

This matrix records facts, not a claim of faithful port completion. Pinning source versions and mapping each supported behavior to upstream fixtures remains necessary for an upstream-parity claim.

RB50 follow-up (unpublished): grapheme-boundary left/right and deletion, display-cell non-word wrapping/cursor, and vertical cursor snapping added with red/green regressions (57/0). Differential combining and ZWJ fixtures now match tlruby for tested layout/right/delete; long ASCII/CJK word policy differences remain. This is progress on selected fixtures, not exhaustive Unicode or upstream parity.

## Edit-cycle comparison
Same short-ASCII fixture and Ruby4.0.1; public `type x → backspace → layout/cursor` repeated, post-run text/rows/cursor equality asserted. Median us textarea/tlruby:1line28.71/3.94;100lines30.86/50.25;1000lines58.55/59.65. Both implementations accumulate their normal history; undo grouping policies differ, so this is not equal memory/undo semantics. Single-line input remains substantially slower in textarea. Raw `/tmp/extension-editor-edited.json`; no claim of adoption readiness.

After measured bulk single-line insertion/deletion (grapheme path retained for Unicode), same input-cycle benchmark:1line textarea4.44us vs tlruby3.84;100lines7.36/50.78;1000lines34.03/61.50. Raw `/tmp/extension-editor-edited-fast.json`; post-operation equal text/rows/cursor assertion passes. This replaces no earlier measurement: it identifies the later revision and still retains tlruby single-line advantage.

Review follow-up: metadata now separates unchanged layout from edit+history work and records the textarea git revision and an explicit TLRUBY_BENCH_REVISION (unknown if not supplied). Historical /tmp measurements above were exploratory and are not release performance guarantees. Multiline paste now uses one literal head/body/tail splice; newlines and suffix combining marks are tested separately.

### Current correctness-cost revision a2532f759ce1c7a92b5ef63b65ae6da4698e3752
Following Unicode seam and owned-history fixes, exact-revision edit-cycle measurements are1line7.15us/3.76(tlruby),100lines28.40/50.64,1000lines197.64/60.47. This supersedes any implication that earlier fast edit numbers describe current source. Deep-copy history temporarily regressed1000line to483.67us; immutableline reuse reduced it but full-array comparisons remain. Raw `/tmp/extension-editor-a2532f7.json` includes revisions/workload metadata. Accuracy takes priority; current performance does NOT justify tlruby replacement.

Final observed edit-cycle revision4e23dc5:1line6.70us vs tlruby3.69;100lines26.26/48.57;1000lines192.80/62.04. The large-document editing regression remains open; unchanged rendering speedup does not cancel it. Broader500-operation Unicode/selection invariant probe passes, but is not exhaustive Unicode conformance.

## Aligned-state cold layout (derived caches cleared only)
Construction and public cursor navigation are outside timing. The benchmark clears only the implementation's derived wrap/layout caches before each request; text/cursor/viewport are unchanged and matching output asserted. Raw `/tmp/extension-editor-cold-aligned.json`. Median textarea/tlruby us:1line19.98/36.05;100lines1823.43/363.13;1000lines18986.54/353.73. Clearing private caches makes this a diagnostic cold-path comparison, not public API setup cost. Textarea rebuilds the entire document, tlruby visits the viewport neighborhood. Current full-document layout architecture is not suitable for claiming competitive cold large-document latency.

## Viewport-prefix layout follow-up (unpublished)
Render/cursor requests now wrap only a logical prefix through the cursor plus viewport height; first-page requests avoid the invisible tail. End-of-document still costs prefix work, so this is not an O(viewport) guarantee for arbitrary positions. A deterministic call-count test fails1000wraps before and permits <=6 for a3-row start view after; end-navigation and external text mutation tests pass (76/0).

Same-state benchmark through actual viewport helper:100line cold190.75us vs tlruby362.10;1000line210.63vs412.91. Warm1000layout2.29vs46.33. Edited1000165.35vs65.75 remains slower due history work; no universal win. Raw `/tmp/extension-editor-viewport-local.json`; source initially measured dirty atop06b45b2, final revision must be remeasured after commit.

## Owned-state and warm end-navigation follow-up
The constructor now copies strings; `lines` permanently marks state as escaped and yields a mutable live array, including across clear/history restoration. Internal unescaped edits copy the array and retain immutable line snapshots; escaped state still uses content validation. Input-cycle1000line improved to~70us versus tlruby57.54 in an exploratory run, still not universally faster.

Cached viewport cursor lookup now indexes visual ranges by logical row. A real equal-output document-end up/down+viewport diagnostic improved~312us to23.01us (tlruby92.44); script benchmark/extension_editor_scroll.rb. This is warm end navigation, not cold end positioning. Exact-revision rerun remains required before any performance release claim.

## Fixed revision76c1185 measurements after ownership and cache review
Exact source76c1185, same Ruby4.0.1/core0.6.1 and tlruby06492cf. Input-cycle us textarea/tlruby:1line4.54/3.40;100lines13.25/52.71;1000lines69.01/57.18. Frame painting sameASCIIoutput:30.20us/~66us. Raw `/tmp/extension-editor-76c1185.json` and `/tmp/extension-frame-76c1185.json`. Single-line and large-document editing still lose in this run; renderer improvement is not a blanket adoption recommendation. Later5db7592 adds a test only (equal-prefix reuse after an edit cycle), not a runtime change.

Frame native-call probe: same 12-row ASCII output uses12 `Frame#set_string` calls and0 `set_cell` calls in both textarea and tlruby adapter. Ruby wrapper instrumentation is part of this run, so its timing is not mixed with earlier uninstrumented timings. This rules out a per-cell FFI explosion for this narrow unstyled path, not for styled/BigText/ScrollView paths.

## Reviewed row-local freeze revision5fc9cb0cf7d44435d638e81c8857314d067dc206
Remove repeated freeze traversal of untouched owned strings; internal edits still duplicate their array, and escaped state remains conservative. Five-sample exact-revision edit-cycle medians:1line5.68us vs tlruby4.11;100lines6.15/53.05;1000lines13.82/56.09. Raw `/tmp/editor-5fc9cb0.json`. Three static reviewers audited every current internal edit family for shared-history ownership and found no blocker; they did not execute tests or certify publication. Additional direct frozen-row regression runs on the owned path (83/0).

The earlier partial-freeze experiment was discarded because its benchmark also rebuilt caches. The later controlled run used equal cache conditions, and the exact-revision result above is the retained measurement. Remaining one-line disadvantage, mutable-state overhead after lines escape, and cold document-end prefix cost remain explicit limitations.
