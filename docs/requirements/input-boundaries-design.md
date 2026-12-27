# Terminal input boundaries

## Acceptance

The user requires safe handling of extended protocols, fragmented Unicode and malformed terminal input. Keep the 0.4.2 queued-Esc behavior. This work does not publish a new gem or broadly reinterpret arbitrary OSC, DCS or APC sequences.

- Unicode: preserve each valid scalar and following key. Discard only malformed key bytes. A new non-continuation starts new input. Never turn pasted controls into keystrokes. Keep Hangul, jamo and multi-scalar emoji as scalar events; do not normalize the stream. Broken Ruby strings have a bounded exception path and drawing still works afterwards.
- Protocols: distinguish absent optional fields from invalid fields. An invalid event kind must not mean press. The modifier number is one plus a mask. Preserve release, alternate keys, SGR mouse, focus and bracketed paste semantics. Recognize a fresh control or Unicode scalar interrupting a partial report. Bound numeric reports independently of paste. One read is not one key.
- Queries: interleaving a keyboard capability query with a user command must not consume or reorder input. Test no reply, flags only, device attributes and complete replies on a controlling PTY. Use one bounded deadline and a single event owner. Settle standalone Esc at a full read boundary, preserving a legitimate Alt combination or paste header that spans two available chunks. No sleep-based ambiguity window. Retain 0.4.2 limitations on truly ambiguous sequences.

## Scope

Keep the shipped Unix parser and mirrored Mio source consistent. Share the smallest useful streaming helper. Preserve Ruby methods, named keys and exception contracts. Keep the MIT sources and a reproducible patch through `ruby script/check_crossterm.rb --write`. Retain Windows guards.

References: [Kitty keyboard protocol](https://sw.kovidgoyal.net/kitty/keyboard-protocol/) and [Unicode 16 core specification, chapter 3](https://www.unicode.org/versions/Unicode16.0.0/core-spec/chapter-3/).

## Verification

Use a bounded real PTY parent, isolated home and deterministic barriers. Write failing regressions against the unmodified 0.4.2 first. Rebuild before checking changes. Preserve existing Esc, paste throughput, sharing, modes, reports and hangup tests. Inspect public events and terminal restoration. Validate both Rust feature configurations, the patch, RBS and the whole Ruby suite. Record an actual negative control per requirement and verify restoration independently.
