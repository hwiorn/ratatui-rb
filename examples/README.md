# ratatui-rb examples

Ruby ports of the upstream ratatui examples, which ratatui groups into two sets:
**Widget Examples** (one per widget) and **App Examples** (small applications).

Run any example directly with plain `ruby` — the examples set up their own load
path and need no bundler:

```sh
# from the ratatui-rb/ directory:
ruby examples/widgets/block.rb        # real terminal; press q to quit
```


Each example uses `examples/example_helper.rb`, which runs a normal terminal
loop but, when `RATATUI_RB_SMOKE=1` is set, renders a single frame into a
headless test backend and exits. `spec/examples_spec.rb` runs every example
that way so the whole set is verified in CI without a TTY.

## Widget Examples (`widgets/`) — all 17 ported ✅

`block`, `paragraph`, `gauge`, `line_gauge`, `sparkline`, `tabs`, `list`,
`barchart`, `barchart_grouped`, `logo`, `calendar`, `chart`, `scrollbar`,
`canvas`, `collapsed_borders`, `shadow`.

## App Examples (`apps/`)

Ported ✅: `minimal`, `hello_world`, `popup`, `todo_list`, `user_input`,
`modifiers`, `colors_rgb`, `weather`, `release_header`, `gauge`, `scrollbar`,
`calendar_explorer`, `color_explorer`, `input_form`, `table`, `chart`,
`canvas`, `constraints`, `flex`, `mouse_drawing` (mouse capture is bound, so
this one works on a mouse-capable terminal), `constraint_explorer`, `layout`,
`demo` (three-tab dashboard) and `demo2` (five-tab themed app). For `demo2`
the `RgbSwatch` gradient background is approximated with a solid theme color
and the screen-clearing "destroy" effect is omitted.

## Tutorial Apps (`tutorials/`) — all 8 ported ✅

Ports of the chapters under the ratatui website's *Tutorials* section:

| File | Chapter |
| --- | --- |
| `hello_ratatui` | the smallest possible app |
| `quickstart` | a bordered, centered greeting |
| `counter` | the counter app (arrow keys) |
| `counter_error_handling` | counter + an error path (overflow exits non-zero) |
| `counter_app` | the same counter, component-architecture style |
| `async_counter` | deferred actions via a Ruby `Thread` + `Queue` |
| `stopwatch` | tick-driven splits + FPS (big-text timer → a paragraph) |
| `json_editor` | a modal key/value editor that prints JSON on exit |

Deferred — require capabilities outside the ratatui binding:

| Example | Needs |
| --- | --- |
| `async-github` | tokio + an HTTP/GitHub client |
| `volatility-surface` | heavy numerical/matrix code |
| `tracing` | the `tracing` ecosystem |
| `hyperlink` | OSC 8 terminal hyperlinks (not bound) |
| `inline` | inline/fixed `Viewport` (not bound) |
| `panic` | Rust panic-hook integration |
| `advanced-widget-impl`, `custom-widget`, `widget-ref-container`, `concepts/state/*` | implementing ratatui's `Widget`/`StatefulWidget` traits in Rust — in Ruby the equivalent is composing existing widgets or writing into a `Buffer`, so these don't map 1:1 |

## Faithfulness notes

A few ratatui APIs are intentionally not bound; ports use an equivalent and say
so in a comment: `Masked` text (→ asterisks), custom gauge/scrollbar symbols
(need a `'static &str`), `Shadow.symbol`/`dimmed` (→ shade shadows),
`Frame#count` (→ a tick counter), and the fixed/inline `Viewport`.
