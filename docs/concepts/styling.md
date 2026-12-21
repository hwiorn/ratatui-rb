# Styling and Text

Text in ratatui-rb is built from three composable layers: `Span` (a styled fragment),
`Line` (a sequence of spans on one row), and `Text` (a sequence of lines). This design
lets you mix styles within a single line and across the terminal window.

To apply color and emphasis, you use `Style` — an immutable builder that combines
foreground color, background color, and text modifiers (bold, italic, underline, etc.).

## The Style Builder

`Style` is immutable: setter methods return a new `Style` object. This makes styles
composable and reusable:

```ruby
red_bold = Ratatui::Style.new.fg(:red).add_modifier(:bold)
on_yellow = Ratatui::Style.new.bg(:yellow)
combined = red_bold.bg(:yellow)  # Overwrites previous bg, if any
```

### Foreground and Background

Use `fg(color)` and `bg(color)` to set text and background colors. Both accept a
`Color`, a named-color symbol (`:red`, `:light_blue`, etc.), or a hex string
(`"#FF0000"`):

```ruby
style = Ratatui::Style.new
  .fg(:white)
  .bg(:black)

# Also valid:
style = Ratatui::Style.new.fg(Ratatui::Color.rgb(255, 0, 0))
style = Ratatui::Style.new.fg("#FF0000")
```

Call `fg()` or `bg()` with no arguments to read the current color:

```ruby
style = Ratatui::Style.new.fg(:red)
current_fg = style.fg  # => Ratatui::Color (red)
```

### Modifiers

Add emphasis with `add_modifier(modifier)`. Pass a single symbol or an array:

```ruby
bold_style = Ratatui::Style.new.add_modifier(:bold)
multi_style = Ratatui::Style.new.add_modifier([:bold, :italic])
```

Valid modifiers are:
- `:bold` — increased weight
- `:dim` — reduced brightness
- `:italic` — slanted
- `:underlined` — underline
- `:slow_blink` — blink slowly (not all terminals support)
- `:rapid_blink` — blink quickly
- `:reversed` — swap foreground and background
- `:hidden` — invisible (but still occupies space)
- `:crossed_out` — strikethrough

Remove modifiers with `remove_modifier(modifier)`, or check for one with `has_modifier?(modifier)`:

```ruby
with_bold = Ratatui::Style.new.add_modifier(:bold)
no_bold = with_bold.remove_modifier(:bold)
is_bold = with_bold.has_modifier?(:bold)  # => true
```

### Resetting Style

`Style.reset` returns a style with no colors or modifiers — useful as a baseline:

```ruby
baseline = Ratatui::Style.reset
styled = baseline.fg(:red).add_modifier(:bold)
```

### Patching Styles

Combine two styles with `patch(other)`. The other style's attributes override yours:

```ruby
base = Ratatui::Style.new.fg(:red).bg(:black)
override = Ratatui::Style.new.fg(:yellow)
result = base.patch(override)  # fg is now yellow, bg stays black
```

## Colors

### Named Colors

Use symbol shortcuts for the 16 standard terminal colors:

```ruby
Ratatui::Style.new.fg(:red)
Ratatui::Style.new.fg(:light_blue)
Ratatui::Style.new.bg(:white)
```

Available symbols: `:black`, `:red`, `:green`, `:yellow`, `:blue`, `:magenta`, `:cyan`,
`:gray`, `:dark_gray`, `:light_red`, `:light_green`, `:light_yellow`, `:light_blue`,
`:light_magenta`, `:light_cyan`, `:white`, `:reset` (terminal default).

### RGB Colors

Create arbitrary RGB colors with `Color.rgb(r, g, b)`:

```ruby
crimson = Ratatui::Color.rgb(220, 20, 60)
style = Ratatui::Style.new.fg(crimson)
```

### Indexed Colors

Use a 256-color palette index (0–255) with `Color.indexed(index)`:

```ruby
style = Ratatui::Style.new.fg(Ratatui::Color.indexed(196))  # Bright red in xterm-256color
```

### Parsing Colors

Parse color names and hex strings with `Color.parse(text)`:

```ruby
red = Ratatui::Color.parse("red")
crimson = Ratatui::Color.parse("#DC143C")
indexed = Ratatui::Color.parse("10")
```

### Advanced Color Space

Convert from HSL or HSLuv with `Color.from_hsl(hue, saturation, lightness)` and
`Color.from_hsluv(hue, saturation, lightness)`. Hue is 0–360, saturation and lightness
are 0–1:

```ruby
# A saturated blue
blue = Ratatui::Color.from_hsl(240, 1.0, 0.5)
style = Ratatui::Style.new.fg(blue)
```

## Span, Line, and Text

### Span

A `Span` is a styled fragment of text — the smallest unit you can style independently.
Create one with `Span.raw(content)` (no style) or `Span.styled(content, style)`:

```ruby
plain = Ratatui::Span.raw("unstyled")
red = Ratatui::Span.styled("error", Ratatui::Style.new.fg(:red))
bold = Ratatui::Span.styled("Important", Ratatui::Style.new.add_modifier(:bold))
```

### Line

A `Line` is a row of spans. Create one from an array of spans with `Line.new(spans)`,
or from a string with `Line.raw(content)` or `Line.styled(content, style)`:

```ruby
# Mix styled and unstyled spans
line = Ratatui::Line.new([
  Ratatui::Span.raw("Normal "),
  Ratatui::Span.styled("error", Ratatui::Style.new.fg(:red)),
  Ratatui::Span.raw(" occurred"),
])

# Shorthand: entire line with one style
line = Ratatui::Line.styled("Warning", Ratatui::Style.new.fg(:yellow))

# Or just text, no style
line = Ratatui::Line.raw("Plain text")
```

Apply a style to all spans in a line (or override individual styles) with `set_style(style)`:

```ruby
line = Ratatui::Line.raw("text text text")
styled = line.set_style(Ratatui::Style.new.fg(:blue))
```

### Text

A `Text` is a sequence of lines. Create one from an array of lines with `Text.new(lines)`,
or use the shorthand constructors:

```ruby
lines = [
  Ratatui::Line.raw("First line"),
  Ratatui::Line.styled("Second line", Ratatui::Style.new.fg(:green)),
  Ratatui::Line.raw("Third line"),
]
text = Ratatui::Text.new(lines)

# Shorthand
text = Ratatui::Text.raw("Simple text")
text = Ratatui::Text.styled("All green", Ratatui::Style.new.fg(:green))
```

Apply a style to all lines with `set_style(style)`:

```ruby
text = Ratatui::Text.new([...])
styled = text.set_style(Ratatui::Style.new.fg(:cyan))
```

## Alignment

`Line` and `Span` support alignment. Use `set_alignment(alignment)`, or the shorthand
methods `left_aligned()`, `centered()`, and `right_aligned()`:

```ruby
line = Ratatui::Line.raw("Hello")
centered = line.centered
right = line.right_aligned
left = line.left_aligned
```

Widgets respect line alignment when rendering. For example, a `Paragraph` will center
a centered line:

```ruby
paragraph = Ratatui::Widgets::Paragraph.new(
  Ratatui::Line.raw("Centered text").centered
)
```

## Using Styles with Widgets

Most widgets accept text and style it. The `Paragraph` widget is the most common:

```ruby
style = Ratatui::Style.new.fg(:white).add_modifier(:bold)
para = Ratatui::Widgets::Paragraph.new(
  Ratatui::Span.styled("Bold and white", style)
).alignment(:center)

terminal.draw do |frame|
  frame.render_widget(para, frame.area)
end
```

You can also apply a widget-level style that colors the background or becomes a
default for unstyled text:

```ruby
text = Ratatui::Line.new([
  Ratatui::Span.raw("Default foreground, "),
  Ratatui::Span.styled("red text", Ratatui::Style.new.fg(:red)),
])
para = Ratatui::Widgets::Paragraph.new(text)
              .style(Ratatui::Style.new.bg(:black))

terminal.draw do |frame|
  frame.render_widget(para, frame.area)
end
```

## Complete Example

Here's a small app that displays mixed styles:

```ruby
require "ratatui"

terminal = Ratatui::Terminal.new

loop do
  terminal.draw do |frame|
    lines = [
      Ratatui::Line.new([
        Ratatui::Span.styled("✓ Success", Ratatui::Style.new.fg(:green)),
        Ratatui::Span.raw(" — operation complete"),
      ]),
      Ratatui::Line.new([
        Ratatui::Span.styled("⚠ Warning", Ratatui::Style.new.fg(:yellow).add_modifier(:bold)),
        Ratatui::Span.raw(" — check your input"),
      ]),
      Ratatui::Line.new([
        Ratatui::Span.styled("✗ Error", Ratatui::Style.new.fg(:red)),
        Ratatui::Span.raw(" — something went wrong"),
      ]),
    ]

    text = Ratatui::Text.new(lines)
    para = Ratatui::Widgets::Paragraph.new(text)
              .alignment(:center)
              .style(Ratatui::Style.new.bg(:black))

    frame.render_widget(para, frame.area)
  end

  break if Ratatui::Events.poll(33) && Ratatui::Events.read[:key] == "q"
ensure
  terminal.close
end
```

## See also

- [Rendering](rendering.md) — immediate mode and the draw cycle
- [Layout](layout.md) — position text in regions
- [Widgets](widgets.md) — use styled text in Paragraph, List, Tabs, and others
