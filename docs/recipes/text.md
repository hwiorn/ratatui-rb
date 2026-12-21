# Text Recipes

Practical solutions for displaying and styling text using `Span`, `Line`, and `Text`.

## Displaying Text

**Problem:** You want to display styled text in your UI.

**Solution:** Use `Span` for styled segments, `Line` for a row of spans, and `Text` (or `Paragraph`) to render.

```ruby
# Simple unstyled text
span = Ratatui::Span.raw("Hello, ratatui-rb!")

# Styled text with color and modifiers
style = Ratatui::Style.new.fg(:yellow).add_modifier(:bold)
span = Ratatui::Span.styled("Important!", style)

# A line with mixed spans
line = Ratatui::Line.new([
  Ratatui::Span.raw("Status: "),
  Ratatui::Span.styled("Ready", Ratatui::Style.new.fg(:green).add_modifier(:bold)),
])

# Render in a paragraph
terminal.draw do |frame|
  paragraph = Ratatui::Widgets::Paragraph.new(line)
    .block(Ratatui::Widgets::Block.bordered.title("Status"))
  frame.render_widget(paragraph, frame.area)
end
```

## Styling Text

**Problem:** You want to apply colors, emphasis, and other visual formatting to text.

**Solution:** Build a `Style` with colors and modifiers, then apply it to spans or lines.

```ruby
# Available modifiers: :bold, :dim, :italic, :underlined, :crossed_out
# Available colors: :red, :green, :blue, :yellow, :cyan, :magenta, :white, :gray, etc.

text_lines = [
  Ratatui::Line.new([
    Ratatui::Span.raw("Normal "),
    Ratatui::Span.styled("Bold", Ratatui::Style.new.add_modifier(:bold)),
    Ratatui::Span.raw(" "),
    Ratatui::Span.styled("Red", Ratatui::Style.new.fg(:red)),
  ]),
  Ratatui::Line.new([
    Ratatui::Span.styled("Bold Red on Yellow",
      Ratatui::Style.new.fg(:red).bg(:yellow).add_modifier(:bold)),
  ]),
  Ratatui::Line.new([
    Ratatui::Span.styled("Italic Green", Ratatui::Style.new.fg(:green).add_modifier(:italic)),
    Ratatui::Span.raw(" and "),
    Ratatui::Span.styled("Underlined Blue",
      Ratatui::Style.new.fg(:blue).add_modifier(:underlined)),
  ]),
]

terminal.draw do |frame|
  paragraph = Ratatui::Widgets::Paragraph.new(Ratatui::Text.new(text_lines))
    .block(Ratatui::Widgets::Block.bordered.title("Styles"))
  frame.render_widget(paragraph, frame.area)
end
```

## Alignment and Wrapping

**Problem:** You want to center text or wrap it across multiple lines.

**Solution:** Use `alignment()` on `Paragraph` for horizontal alignment, and `wrap()` for text wrapping.

```ruby
terminal.draw do |frame|
  width = frame.area.width

  # Left-aligned (default)
  left = Ratatui::Widgets::Paragraph.new("Left aligned")
    .alignment(:left)

  # Centered
  centered = Ratatui::Widgets::Paragraph.new("Centered text")
    .alignment(:center)

  # Right-aligned
  right = Ratatui::Widgets::Paragraph.new("Right aligned")
    .alignment(:right)

  # Wrapped text
  long_text = "This is a very long text that will be wrapped across multiple lines if the paragraph is rendered in a narrow area."
  wrapped = Ratatui::Widgets::Paragraph.new(long_text)
    .wrap(true)  # Enable text wrapping

  # You can combine: centered and wrapped
  both = Ratatui::Widgets::Paragraph.new(long_text)
    .alignment(:center)
    .wrap(true)

  # Render them
  top, bottom = Ratatui::Layout.vertical([
    Ratatui::Constraint.percentage(50),
    Ratatui::Constraint.percentage(50),
  ]).split(frame.area)

  frame.render_widget(wrapped.block(Ratatui::Widgets::Block.bordered), top)
  frame.render_widget(both.block(Ratatui::Widgets::Block.bordered), bottom)
end
```

## See also

- [Rendering](../concepts/rendering.md) — How immediate-mode drawing works
- [Widgets: Paragraph](../concepts/widgets.md#paragraph) — Text widget reference
- [Reference: Style](../README.md#style) — Colors, modifiers, and styling methods
