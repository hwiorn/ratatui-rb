# Testing Recipes

Practical solutions for testing ratatui-rb apps and widgets using the headless test backend.

## Render to a Test Buffer

**Problem:** You want to verify that your widget renders correctly without opening a real terminal.

**Solution:** Create a `Terminal` with `Terminal.test(width, height)` and read the buffer after drawing.

```ruby
require "ratatui"

# Create a headless terminal (no TTY, no raw mode)
terminal = Ratatui::Terminal.test(80, 24)

# Render your widget
terminal.draw do |frame|
  paragraph = Ratatui::Widgets::Paragraph.new("Hello, test!")
    .block(Ratatui::Widgets::Block.bordered.title("Test"))
  frame.render_widget(paragraph, frame.area)
end

# Read the buffer
buffer = terminal.buffer

# Check cell at (x, y)
cell = buffer.cell(0, 0)
puts cell.symbol  # "┌" (top-left border)

# Convert entire buffer to text (utility function)
def buffer_to_s(buffer, cols, rows)
  rows.times.map do |y|
    (0...cols).map { |x| buffer.cell(x, y)&.symbol || " " }.join.rstrip
  end.join("\n")
end

output = buffer_to_s(buffer, 80, 24)
puts output

terminal.close
```

## RSpec Test Example

**Problem:** You want to write RSpec specs that verify widget rendering.

**Solution:** Create a test helper that renders to a test backend and asserts on the buffer.

```ruby
# spec/widget_spec.rb
require "spec_helper"

describe "Custom widget" do
  it "renders a title correctly" do
    terminal = Ratatui::Terminal.test(20, 10)

    terminal.draw do |frame|
      widget = Ratatui::Widgets::Paragraph.new("Hello")
        .block(Ratatui::Widgets::Block.bordered.title("Title"))
      frame.render_widget(widget, frame.area)
    end

    # Read a specific cell
    cell = terminal.buffer.cell(1, 0)
    expect(cell.symbol).to eq("T")  # First letter of "Title"

    terminal.close
  end

  it "renders styled text with correct appearance" do
    terminal = Ratatui::Terminal.test(30, 10)

    terminal.draw do |frame|
      style = Ratatui::Style.new.fg(:green).add_modifier(:bold)
      line = Ratatui::Line.new([
        Ratatui::Span.styled("Success", style),
      ])
      widget = Ratatui::Widgets::Paragraph.new(line)
      frame.render_widget(widget, frame.area)
    end

    # Verify text content (symbol property)
    cell = terminal.buffer.cell(0, 0)
    expect(cell.symbol).to eq("S")

    # Verify style applied
    expect(cell.style.fg).to eq(Ratatui::Color.named(:green))
    expect(cell.style.has_modifier?(:bold)).to be(true)

    terminal.close
  end
end
```

## Test with State Changes

**Problem:** You want to test how your widget responds to state changes (e.g., list selection).

**Solution:** Use stateful widgets with mutable state objects, render multiple times, and verify each frame.

```ruby
# spec/list_spec.rb
describe "List widget selection" do
  it "highlights selected item" do
    terminal = Ratatui::Terminal.test(40, 20)

    # Create list state
    list_state = Ratatui::Widgets::ListState.new
    list_state.select(0)

    # Render with state
    terminal.draw do |frame|
      items = %w[Alpha Beta Gamma].map { |s| Ratatui::Widgets::ListItem.new(s) }
      list = Ratatui::Widgets::List.new(items)
        .highlight_symbol("> ")
      frame.render_stateful_widget(list, frame.area, list_state)
    end

    # Verify first item is highlighted
    cell = terminal.buffer.cell(0, 0)
    expect(cell.symbol).to eq(">")

    # Change selection
    list_state.select(1)

    terminal.draw do |frame|
      items = %w[Alpha Beta Gamma].map { |s| Ratatui::Widgets::ListItem.new(s) }
      list = Ratatui::Widgets::List.new(items)
        .highlight_symbol("> ")
      frame.render_stateful_widget(list, frame.area, list_state)
    end

    # Verify second item is now highlighted
    # (The highlight appears on the line containing "Beta")

    terminal.close
  end
end
```

## Capture Output as Text

**Problem:** You want to generate a plain-text snapshot of the rendered output for comparison.

**Solution:** Convert the buffer to a string and compare or print for manual inspection.

```ruby
require "ratatui"

def render_and_capture(width, height)
  terminal = Ratatui::Terminal.test(width, height)

  terminal.draw do |frame|
    block = Ratatui::Widgets::Block.bordered.title("Demo")
    widget = Ratatui::Widgets::Paragraph.new("Content").block(block)
    frame.render_widget(widget, frame.area)
  end

  buffer = terminal.buffer
  output = (0...height).map do |y|
    (0...width).map { |x| buffer.cell(x, y)&.symbol || " " }.join.rstrip
  end.join("\n")

  terminal.close
  output
end

# Capture and print
output = render_and_capture(20, 10)
puts output

# Or use in a test
expected = <<~TEXT
  ┌────────────────┐
  │Content        │
  └────────────────┘
TEXT

# Compare (note: border symbols may vary; use fuzzy matching in real tests)
```

## See also

- [Rendering](../concepts/rendering.md) — How the draw cycle works
- [Backends](../concepts/backends.md) — Terminal backends (real vs. test)
- [Reference: Terminal.test](../README.md#terminal) — Test backend API
