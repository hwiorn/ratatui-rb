# Hello, ratatui-rb

This tutorial guides you through creating the simplest possible ratatui-rb application: displaying text on the screen and quitting when any key is pressed. It demonstrates the core pieces every ratatui-rb app needs.

## What you'll build

A single-screen TUI that renders "hello world" and quits on the next key press.

## Prerequisites

- Ruby 3.1+ installed
- The `ratatui` gem installed (see [Installation](../installation.md))

## The complete code

```ruby
require_relative "../example_helper"

W = Ratatui::Widgets

view = lambda do |frame|
  frame.render_widget(W::Paragraph.new("hello world"), frame.area)
end

ExampleHelper.run(view: view, quit: ->(event) { event[:type] == :key })
```

Save this as `hello_ratatui.rb` in your project directory and run:

```sh
ruby hello_ratatui.rb
```

Press any key to exit and return to the terminal.

## Breaking it down

### The widget helper

```ruby
W = Ratatui::Widgets
```

This is a shorthand alias to avoid typing the full `Ratatui::Widgets::` prefix throughout the example. This is a common pattern in ratatui-rb code.

### The view

```ruby
view = lambda do |frame|
  frame.render_widget(W::Paragraph.new("hello world"), frame.area)
end
```

The **view** is a lambda (anonymous function) that takes a `Frame` and renders widgets into it. This is the immediate-mode rendering pattern: every draw cycle, your view block is called to render the entire UI from scratch.

The lambda receives a `frame`, which represents the current drawing surface. `frame.area` is the full screen rectangle. The `Paragraph` widget renders text into whatever rectangle you provide — in this case, the entire screen.

### Running the app

```ruby
ExampleHelper.run(view: view, quit: ->(event) { event[:type] == :key })
```

`ExampleHelper.run` is the standard entry point for ratatui-rb examples. It:

1. Opens a real terminal in raw mode and switches to the alternate screen (or uses a headless test backend if `RATATUI_RB_SMOKE` is set)
2. Loops forever, redrawing the view and polling for events
3. Passes each event to the `quit` lambda
4. Exits when `quit` returns `true`
5. Restores the terminal on exit

The **quit** lambda here returns `true` whenever any key is pressed (`event[:type] == :key`), so the app exits on the first keystroke.

## Running headless (for tests)

To verify the example renders correctly without a TTY, set the `RATATUI_RB_SMOKE` environment variable:

```sh
RATATUI_RB_SMOKE=1 ruby hello_ratatui.rb
```

This renders one frame into a test backend and prints the output as plain text. No terminal is needed.

## See also

- [Rendering](../concepts/rendering.md) — understand the draw loop and immediate-mode rendering
- [Event Handling](../concepts/event-handling.md) — how to read keyboard and mouse input
- [Counter App tutorial](counter-app.md) — add state and keyboard interactivity
