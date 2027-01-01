# RB30 boundary follow-up
Allium: `docs/requirements/textarea-review.allium`.

Reuse snapshot equality to commit history only after a real edit, retaining redo for no-ops. Pass the pre-merge join length into anchor translation in both merge directions. Clip ASCII line-number gutter before any write and return when no body cell fits. Compare snapshots around key handling to honor changed-state return values. No new dependency or API. TDD remote regressions for populated redo/no-op head+end deletion, backward/forward anchor mapping, one-cell/empty gutter sentinel bounds, and unchanged navigation/paste. Then full textarea, RBS, strict gem build; independent re-review.
