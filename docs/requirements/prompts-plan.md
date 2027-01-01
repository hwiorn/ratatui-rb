# RB37 Prompt plan
Allium: `docs/requirements/prompts.allium`

Provide an original Ruby TextPrompt with active/submitted/cancelled lifecycle, grapheme-indexed cursor, and bounded rendering through the existing core Paragraph. This is a text prompt subset, not a claim of full upstream tui-prompts parity. No password or multiline editor is introduced.

TDD: public require tests first (edit/paste/delete/navigation, release, completion, reset, CJK/combining characters, bounded and real Frame rendering), then implementation, RBS, full gem suite and strict build. Input remains Ruby event hashes; no new dependency or I/O. Cost is linear in prompt text; rendering delegates display-width handling to native Paragraph.

## Review follow-up: visible insertion cursor
RB37 EM found cursor state disconnected from rendering. Reuse Paragraph for clipping; select a grapheme-aligned suffix of label plus value so the active insertion cell is within width, using Span width rather than byte/grapheme counts for terminal position. Set the Frame cursor only while active; Buffer stays text-only. No new public API or dependency.

TDD: overflow text and end-cell visibility, Home navigation, CJK/combining display widths, nonzero origins, completion hides cursor, and existing clipping/empty-area behavior. Run focused specs red before implementation, then all widgets, RBS and strict packaging remotely.
