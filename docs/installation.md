# Installation

## Prerequisites

For supported CRuby platforms, install the binary gem without Rust. Only source builds require the following:

1. **Ruby 3.1 or later** — Check your version with `ruby --version`.
2. **A Rust toolchain** (1.88 or later) — Install from [rustup.rs](https://rustup.rs) with:
   ```sh
   curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh
   ```
   After installation, reload your shell or run `source $HOME/.cargo/env`.

3. **Basic build tools** — on macOS, Xcode Command Line Tools (`xcode-select --install`); on Linux, typical C build toolchain.

Verify your Rust installation:

```sh
cargo --version
rustc --version
```

## Installing the gem

Add `ratatui-rb` to your `Gemfile`:

```ruby
gem "ratatui-rb"
```

Then run:

```sh
bundle install
```

Or install directly:

```sh
gem install ratatui-rb
```

Source installation will compile the Rust native extension. This typically takes 1–2 minutes on first install. Subsequent installs use cached builds and are faster.

## Verifying the installation

Create a file `test.rb`:

```ruby
require "ratatui"

puts "ratatui-rb #{Ratatui::VERSION} loaded successfully"
puts "Native extension version: #{Ratatui.native_version}"
```

Run it:

```sh
ruby test.rb
```

You should see output like:

```
ratatui-rb 0.2.1 loaded successfully
Native extension version: 0.2.1
```

If you see an error, check [Troubleshooting](#troubleshooting) below.

## Building from source

To install directly from a local clone (for development):

```sh
git clone https://github.com/hwiorn/ratatui-rb
cd ratatui-rb
bundle install
bundle exec rake compile
```

This builds the extension in `lib/ratatui/ratatui_rb.so` (or `.bundle` on macOS). You can then `require "ratatui"` from that directory.

## Features

`ratatui-rb` compiles the ratatui library with these features enabled:

- **`default`** — Includes the crossterm backend (keyboard and mouse events on Windows, macOS, and Linux).
- **`scrolling-regions`** — Optimized redraws for scrolling content (reduces flicker).
- **`palette`** — Support for HSL and HSLuv color spaces via `Color.from_hsl` and `Color.from_hsluv`.

These features are pinned in the gem and cannot be customized at install time.

## Troubleshooting

### "Could not find Rust toolchain"

Ensure Rust is installed and in your `PATH`. After running `rustup`, restart your shell:

```sh
source $HOME/.cargo/env
```

Then retry the gem install.

### "extconf.rb failed with exit status 1"

The Rust compiler may have run out of memory (especially on resource-constrained systems). Try:

1. Increase system memory or close other applications.
2. Set an environment variable to limit parallel compilation:
   ```sh
   CARGO_BUILD_JOBS=2 gem install ratatui-rb
   ```

### "native extension for ratatui could not be loaded"

The compiled `.so` or `.bundle` file may be missing or incompatible with your Ruby version. Reinstall:

```sh
gem uninstall ratatui-rb
gem install ratatui-rb
```

### "undefined method `native_version'"

You have an older version of the gem. Update:

```sh
gem update ratatui-rb
bundle update ratatui-rb
```

### "library not found for -lfoo" (linker error)

On macOS, ensure Xcode Command Line Tools are up to date:

```sh
xcode-select --install
```

On Linux, install development headers for your system's C library.

## Next steps

Once installed, see [Getting Started](getting-started.md) for your first program.
