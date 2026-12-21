# ratatui-rb Documentation

`ratatui-rb` exposes the [ratatui](https://ratatui.rs) Rust terminal-UI library
to Ruby through a native extension. These docs cover the binding's Ruby API —
the immediate-mode render model, layout, widgets, styling, events, and the
terminal backends — adapted from the [ratatui website](https://ratatui.rs) for
the Ruby surface.

> Building a higher-level, declarative UI? See the
> [Glimmer DSL for ratatui](https://github.com/hwiorn/glimmer-dsl-ratatui), which layers a data-binding DSL on
> top of this binding.

## Getting started

- [Installation](installation.md) — install the gem and the Rust toolchain it
  compiles against.
- [Getting Started](getting-started.md) — your first ratatui-rb program.

## Concepts

- [Rendering](concepts/rendering.md) — immediate-mode rendering and the draw loop.
- [Layout](concepts/layout.md) — splitting the screen with `Rect`, `Constraint`, and `Layout`.
- [Widgets](concepts/widgets.md) — the widget catalogue and how to render them.
- [Styling and Text](concepts/styling.md) — `Style`, `Color`, `Modifier`, and `Span`/`Line`/`Text`.
- [Event Handling](concepts/event-handling.md) — reading keyboard and mouse events.
- [Backends and the Terminal](concepts/backends.md) — the real terminal, the test backend, raw mode.

## Tutorials

- [Hello Ratatui](tutorials/hello-ratatui.md) — the smallest possible app.
- [Counter App](tutorials/counter-app.md) — state, input, and a custom layout.
- [JSON Editor](tutorials/json-editor.md) — a multi-screen, stateful application.

## Recipes

- [Layout recipes](recipes/layout.md) — centering, grids, dynamic layouts.
- [Displaying and styling text](recipes/text.md).
- [Testing](recipes/testing.md) — rendering into the test backend and asserting output.
- [Widget recipes](recipes/widgets.md) — `Block`, `Paragraph`, and friends.

## Reference

- Hand-written RBS type signatures: [`sig/ratatui.rbs`](../sig/ratatui.rbs).
- Runnable examples: [`examples/`](../examples/) (widgets, apps, and tutorials).
