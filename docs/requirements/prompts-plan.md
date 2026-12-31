# RB37 Prompt plan
Allium: `docs/requirements/prompts.allium`

Provide an original Ruby TextPrompt with active/submitted/cancelled lifecycle, grapheme-indexed cursor, and bounded rendering through the existing core Paragraph. This is a text prompt subset, not a claim of full upstream tui-prompts parity. No password or multiline editor is introduced.

TDD: public require tests first (edit/paste/delete/navigation, release, completion, reset, CJK/combining characters, bounded and real Frame rendering), then implementation, RBS, full gem suite and strict build. Input remains Ruby event hashes; no new dependency or I/O. Cost is linear in prompt text; rendering delegates display-width handling to native Paragraph.
