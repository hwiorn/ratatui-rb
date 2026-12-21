# Rendering

UI libraries broadly fall into two paradigms: *retained mode* and *immediate
mode*. Most traditional GUI toolkits are retained mode — you create widget
objects once and later mutate their properties. ratatui (and therefore
`ratatui-rb`) uses **immediate mode**: the UI is redrawn from scratch every
frame, based on the current application state. There is no persistent widget
tree in memory.

## Immediate mode in practice

You draw the whole UI inside `terminal.draw`, every frame:

```ruby
loop do
  terminal.draw do |frame|
    if state[:show_details]
      frame.render_widget(Ratatui::Widgets::Paragraph.new(state[:details]), frame.area)
    else
      frame.render_widget(Ratatui::Widgets::Paragraph.new("Press d for details"), frame.area)
    end
  end

  handle_events(state)
end
```

Because the frame is rebuilt from `state` each time, the screen is always a
direct reflection of your data. There is nothing to keep in sync: to hide a
widget, simply don't render it this frame.

### Advantages

- **Simplicity** — UI logic is a pure function of application state; you never
  reconcile a widget's past and present.
- **Flexibility** — change the layout or which widgets appear at any time, just
  by branching on state.

### Trade-offs

- **You own the loop.** Nothing redraws unless you call `terminal.draw`. If your
  thread blocks, the UI freezes until it resumes.
- **You own input.** ratatui-rb renders to the terminal; reading keyboard and
  mouse events is a separate step (see [Event Handling](event-handling.md)).

## The draw cycle

`terminal.draw { |frame| ... }` does three things each call:

1. Hands you a `Frame` for the current back buffer.
2. Runs your block, where you render widgets into regions of `frame.area`.
3. Computes the diff against the previous frame and flushes only the changed
   cells to the terminal — efficient even though you "redraw everything".

The `Frame` is only valid inside the block. `frame.area` returns the full
screen `Rect`; `frame.render_widget(widget, rect)` draws a stateless widget, and
`frame.render_stateful_widget(widget, rect, state)` draws one backed by a
persistent state object (a `ListState`, `TableState`, or `ScrollbarState`).

```ruby
list_state = Ratatui::Widgets::ListState.new
list_state.select(0)

terminal.draw do |frame|
  items = %w[alpha beta gamma].map { |s| Ratatui::Widgets::ListItem.new(s) }
  list = Ratatui::Widgets::List.new(items).highlight_symbol("> ")
  frame.render_stateful_widget(list, frame.area, list_state)
end
```

> Using the `Frame` after its block has returned raises a `RuntimeError` — the
> binding guards the transient frame pointer with a generation counter, so a
> stale frame can never corrupt memory.

## A complete render loop

```ruby
require "ratatui"

terminal = Ratatui::Terminal.new
progress = 0.0

loop do
  terminal.draw do |frame|
    gauge = Ratatui::Widgets::Gauge.new.ratio(progress)
              .block(Ratatui::Widgets::Block.bordered.title("Loading"))
    frame.render_widget(gauge, frame.area)
  end

  if Ratatui::Events.poll(33) # ~30 fps
    event = Ratatui::Events.read
    break if event[:type] == :key && event[:key] == "q"
  end
  progress = (progress + 0.01).clamp(0.0, 1.0)
ensure
  terminal.close
end
```

The loop redraws on a steady cadence (here every ~33 ms) so the gauge animates,
and quits on `q`. This render-poll-update structure is the backbone of every
ratatui-rb app.

## See also

- [Layout](layout.md) — divide `frame.area` into regions.
- [Widgets](widgets.md) — what you can render.
- [Event Handling](event-handling.md) — the other half of the loop.
- [Backends and the Terminal](backends.md) — real vs. test rendering.
