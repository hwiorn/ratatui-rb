# Native terminal modes and bounded image transfer

## Acceptance

The companion extension supports the tlruby stage 2 terminal packet. Match the existing full-screen, Esc, borrowed-frame, terminal-restoration, colour, image and input behavior. The native product changes are separate from the caller and no tag is authorized here.

### Inline

Keep `Terminal.new` with no options full screen. Add a validated positive row count through `Terminal.new(inline: rows)` and `insert_before` for bounded styled rows outside a frame borrow. Use native inline viewport semantics. Translate the viewport origin once so Ruby frame and cursor coordinates stay local and correct. Preserve a shell prefix and other applications' output. No unconditional full-screen init or cleanup, alternate screen switch, duplicate row or cursor jump. Limit discovery waits, retain queued keys, restore modes only when owned, and verify real full-screen return. Test partial open, resize, draw errors, suspend and close.

### Pictures

Use bounded existing image decoding, never an external converter. Accept image bytes and constrained cell rectangles, slot and frame numbers, not caller-specified terminal control strings. Provide Kitty, iTerm2 and sixel output only for positively identified protocols; ambiguous or unsupported hosts, multiplexers and test terminals keep the text marker. Serialize writes with drawing and protect cursor position. Use bounded local prepared-frame caching, upload reuse where supported, skip repeats, retire only owned placements on cover, replacement, resize, error and close. Verify actual encoded raster samples on the PTY, not just protocol prefixes. Rendering failure must not discard image data. Keep methods small and document exact contracts in the signatures.

## Single reader

[Kitty clipboard protocol](https://sw.kovidgoyal.net/kitty/clipboard/): explicit reads only. One active opaque request id per terminal and a bounded aggregate deadline. Send the read request only upon a user action, never enable unsolicited paste mode. Use the same reader as keys, not a new thread on stdin. Preserve unrelated Esc, Alt+], focus, bracketed paste, queries and ordinary keys around fragment boundaries. Treat only the exact protocol prefix specially. Do not expose any clipboard report as a stream of typed keys. Drop expired and mismatched replies.

Accept a valid correlation id echoed on all fragments. Require OK then validated image MIME and independently padded DATA chunks through DONE; return one bounded typed result or an explicit failure on invalid input. Use strict base64, maximum 4,096 decoded bytes per chunk and explicit caps on header, per-packet storage, packet count, cumulative decoded bytes and elapsed time. Terminal data cannot name a filesystem path. Unsolicited, stale, malformed or overlong frames must not become input. Preserve exact non-paste input recovery from `input-boundaries` including a packet straddling 1,024 bytes.

## Verification

Real compiled Ruby RSpec on PTYs, exact decoded pixels, event order, bounded byte deltas and restored modes. Check patch reproduction, both Rust feature selections, the whole suite and runtime types. Keep source attribution and the native build cache isolated. The dependency on approved input-boundaries is mandatory before the final build.
