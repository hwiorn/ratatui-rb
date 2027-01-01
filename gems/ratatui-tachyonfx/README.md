# ratatui-tachyonfx

Initial native binding to tachyonfx 0.25.3. This release implements only a
stateless foreground FadeTo, not the complete upstream effect catalog.

```ruby
require "ratatui/tachyonfx"
effect = Ratatui::Tachyonfx::FadeTo.new([255, 0, 0], duration_ms: 1000)
# Inside a draw block, after drawing RGB-colored content:
effect.render(frame, frame.area, elapsed_ms: 500)
```

The bridge accepts rows, RGB arrays and timing integers. No core native types
cross the shared-object boundary. RGB foreground and a small named-color
subset use conventional RGB approximations, not the terminal theme palette.
Reset/default, indexed and unsupported named foregrounds are left unchanged;
other supported cells in the same area still fade.
The effect is recreated at absolute elapsed time. Input grids are limited to
one million cells. Source installation requires Rust and Ruby development
headers. The gem-local Cargo workspace does not require the monorepo root.

The extension builds with `cargo build --release` in
`ext/ratatui_tachyonfx`; use normal RubyGems installation for packaged builds.
Licensed MIT. Uses tachyonfx (MIT) as a linked dependency.

Each render uses current target foregrounds as its source. Redraw original
source content before every application, including backward time seeks.
Repeated application to faded cells compounds the fade. This object does
not retain original colors. Times must fit unsigned 32-bit milliseconds.

The original published 0.1.0 gem is source-only. Platform binary packages
require full ABI build and installed-gem verification before release; no
compiler-free installation is claimed for that published source version.
