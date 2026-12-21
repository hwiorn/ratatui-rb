# Widget Recipes

Practical solutions for common widget customization and composition patterns.

## Decorate with Block

**Problem:** You want to add a border, title, padding, or shadow to a widget.

**Solution:** Build a `Block` and pass it to the widget's `block()` method.

```ruby
S = Ratatui::Style
W = Ratatui::Widgets

# Basic bordered block with title
block = W::Block.bordered.title("My Widget")

# Customize border style and type
block = W::Block.bordered
  .border_type(:rounded)  # :rounded, :thick, :double, :plain
  .border_style(S.new.fg(:blue).add_modifier(:bold))
  .title("Header")
  .title_bottom("Footer")
  .title_alignment(:center)

# Add padding
block = W::Block.bordered
  .title("Padded")
  .padding(1, 2, 1, 2)  # top, right, bottom, left (in cells)

# Add shadow
shadow = W::Shadow.overlay.style(S.new.fg(:gray)).offset(2, 1)
block = W::Block.bordered
  .title("With Shadow")
  .shadow(shadow)

# Render any widget with a block
terminal.draw do |frame|
  content = W::Paragraph.new("Inside the block")
  widget = content.block(block)
  frame.render_widget(widget, frame.area)
end
```

## Format a Paragraph

**Problem:** You want to display multi-line text with wrapping, alignment, or scrolling.

**Solution:** Configure `Paragraph` with alignment, wrapping, and scroll offsets.

```ruby
W = Ratatui::Widgets
S = Ratatui::Style

text = "This is a long text that might wrap across multiple lines " \
       "if the paragraph is rendered in a narrow area. " \
       "You can control its alignment and whether it wraps."

terminal.draw do |frame|
  left, right = Ratatui::Layout.horizontal([
    Ratatui::Constraint.percentage(50),
    Ratatui::Constraint.percentage(50),
  ]).split(frame.area)

  # Left: wrapped, left-aligned (default)
  wrapped = W::Paragraph.new(text)
    .wrap(true)
    .alignment(:left)
    .style(S.new.fg(:white))
  frame.render_widget(wrapped, left)

  # Right: centered and wrapped
  centered = W::Paragraph.new(text)
    .wrap(true)
    .alignment(:center)
    .style(S.new.fg(:cyan))
  frame.render_widget(centered, right)
end
```

## Multi-line Paragraph with Mixed Styles

**Problem:** You want to display multiple lines with different styles and formatting.

**Solution:** Build a `Text` with multiple `Line` objects, each containing styled `Span`s.

```ruby
W = Ratatui::Widgets
S = Ratatui::Style

text = Ratatui::Text.new([
  Ratatui::Line.new([
    Ratatui::Span.styled("Recipe: ", S.new.add_modifier(:bold)),
    Ratatui::Span.raw("Ratatouille"),
  ]),
  Ratatui::Line.new([
    Ratatui::Span.styled("Ingredients:", S.new.fg(:green).add_modifier(:bold)),
  ]),
  Ratatui::Line.new([
    Ratatui::Span.raw("  • "),
    Ratatui::Span.styled("Bell Peppers", S.new.fg(:red)),
    Ratatui::Span.raw(", "),
    Ratatui::Span.styled("Eggplant", S.new.fg(:purple)),
    Ratatui::Span.raw(", "),
    Ratatui::Span.styled("Tomatoes", S.new.fg(:yellow)),
  ]),
  Ratatui::Line.new([
    Ratatui::Span.raw("  • "),
    Ratatui::Span.styled("Onion, Garlic", S.new.fg(:cyan)),
  ]),
  Ratatui::Line.new([
    Ratatui::Span.styled("Instructions:", S.new.fg(:yellow).add_modifier(:bold)),
  ]),
  Ratatui::Line.new([
    Ratatui::Span.styled("Slice and layer the vegetables, then bake.",
      S.new.fg(:white).add_modifier(:italic)),
  ]),
])

terminal.draw do |frame|
  paragraph = W::Paragraph.new(text)
    .block(W::Block.bordered.title("Recipe"))
    .wrap(true)
  frame.render_widget(paragraph, frame.area)
end
```

## Use Block Sizes and Constraints

**Problem:** You want to know how much space a block takes after applying padding.

**Solution:** Use `block.inner(area)` to get the content area inside the borders and padding.

```ruby
W = Ratatui::Widgets

terminal.draw do |frame|
  block = W::Block.bordered
    .title("My Block")
    .padding(1, 2, 1, 2)

  # Get the full area
  block_area = frame.area

  # Get the inner area (after border and padding are applied)
  inner_area = block.inner(block_area)

  # Render the block itself
  frame.render_widget(block, block_area)

  # Render content inside the inner area
  paragraph = W::Paragraph.new("This content fits inside the border and padding")
  frame.render_widget(paragraph, inner_area)
end
```

## See also

- [Text](./text.md) — Styling and formatting text
- [Layout](./layout.md) — Dividing areas and positioning
- [Widgets](../concepts/widgets.md) — Full widget reference
- [Reference: Widgets](../README.md#widgets) — All widget methods and options
