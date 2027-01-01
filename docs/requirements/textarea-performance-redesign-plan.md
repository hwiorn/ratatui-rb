# Textarea performance structural follow-up

Observed exact workload: large-document cold layout and edit cycles remain slower than tlruby despite cached painting gains. Do not claim overall adoption readiness.

## Constraints
- Public `lines` exposes mutable Array/String values; must not silently freeze them or ignore mutations.
- History owns immutable content, Unicode cursor boundaries and selection policies must survive optimization.
- Published versions/tags stay immutable; no lowering correctness tests.

## Next slice design
Track touched logical rows for internal edits and maintain per-row owned layout/history entries, with a document sequence epoch for insert/delete/reorder. Before every public operation that consumes exposed state, reconcile externally changed rows; retain a slow full comparison only when references have escaped through `lines`. For callers who never read mutable `lines`, internal mutation transactions may use row-local invalidation. This requires making lines access explicit without changing its returned object's mutability. Do not infer that external references cannot exist after returning them.

Rendering should walk logical rows around the cursor and collect only viewport rows, rather than constructing a global array. Preserve public scroll's visual-row semantics with an index updated for touched rows. Compare cold first view, cursor-near-end, edit single row, multiline paste and external reorder.

## Required evidence before implementation/release
TDD repeated external array/String mutation after escape, undo alias safety, viewport changes, all Unicode seam fixtures, random mixed operations. Benchmark same Ruby/core/output and equivalent pre-positioned state; include elapsed p50/p95, allocations, history growth and FFI call counts. A strict new opt-in immutable document API is a separate versioned design decision, not a hidden optimization.
