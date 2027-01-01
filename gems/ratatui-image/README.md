# ratatui-image (initial encoder binding)

Links ratatui-image 13.0.0-rc.4 with default features disabled, and the image
crate with PNG/JPEG codecs only. No chafa, terminal query or stdout write is
performed. Source installation requires Rust and Ruby development headers.

```ruby
require "ratatui/image"
symbols = Ratatui::Image.encode(png_bytes, "sixel", columns, rows, image_id)
```

`encode` returns row-major diagnostic symbol strings. `encode_packet` returns
JSON with symbol, RGB foreground/background, diff option and Kitty cleanup.
No Rust pointers cross the boundary.

```ruby
require "ratatui"
image = Ratatui::Image::ProtocolImage.new(png_bytes, protocol: "kitty",
  width: columns, height: rows, image_id: unique_nonzero_id)
# During draw, after drawing other content:
image.render(frame, area)
# When discarding the image, retain image.delete_sequence and emit it through
# the application-owned terminal output path between draw calls.
```

ProtocolImage needs the new core Cell diff-metadata API in this repository.
Static geometry only: reconstruct to resize. Each live Kitty image must have
an application-assigned distinct ID. The default ID 1 is only for a single
image. Cleanup is explicit; constructors/destructors never write to a terminal.
No claim of real-terminal visual compatibility is made yet: tests validate
encoding and metadata through TestBackend, not an actual Kitty/Sixel display.

Limits: 16 MiB input, 4 million decoded pixels, 64 MiB decoder allocation,
100000 output cells. Only explicit `kitty` and `sixel` protocols are supported.
Grid dimensions must be positive. The image is not resized to match cell font
metrics by this low-level encoder; callers supply pre-sized image data.

MIT. Linked dependencies ratatui-image and image retain their own licenses.

Encoding currently holds the Ruby GVL; this API is synchronous. Limits do not
constitute a latency guarantee. Pre-encode before the interactive draw loop.

Release ordering: install/publish core ratatui-rb 0.6.0 before this image gem.
The required Cell diff metadata is part of that unreleased core version; no older
published core is claimed compatible. The six extension gems publish only after
core 0.6.0 is available.
