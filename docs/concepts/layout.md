# Layout

The coordinate system in ratatui-rb runs left to right, top to bottom, with the
origin `(0, 0)` in the top-left corner of the terminal. The x and y coordinates
are represented as integers and are generally listed in that order: `x`, `y`.

Layouts and widgets form the basis of the UI in ratatui-rb. A `Layout` divides
the screen into rectangular regions according to a list of `Constraint` rules,
and you render widgets into those regions. This separation of concerns—layout
first, widgets second—makes it natural to build responsive terminal UIs that
adapt to the window size.

## Basic concepts

### Rect, Size, Position, and Margin

A `Rect` is a rectangular area: `new(x, y, width, height)`. You pass a `Rect`
to `frame.render_widget` to specify where a widget should draw:

```ruby
area = Ratatui::Rect.new(0, 0, 40, 20)
frame.render_widget(my_widget, area)
```

Related types:
- **`Ratatui::Size`**: A width/height pair. Returned by `Rect#as_size`.
- **`Ratatui::Position`**: An x/y pair. Returned by `Rect#as_position`.
- **`Ratatui::Margin`**: Horizontal and vertical insets applied when shrinking a
  `Rect`. Use `Rect#inner(margin)` to shrink a rect by a margin (e.g., to
  account for a border inside a widget).

```ruby
# Shrink a rect by a 2-cell horizontal and 1-cell vertical margin
margin = Ratatui::Margin.new(2, 1)
inner_area = outer_area.inner(margin)
```

### Layout and Constraint

A `Layout` takes a direction (`:vertical` or `:horizontal`) and an array of
`Constraint` objects, then divides a `Rect` into sub-rects according to those
constraints:

```ruby
layout = Ratatui::Layout.vertical([
  Ratatui::Constraint.percentage(50),
  Ratatui::Constraint.percentage(50)
])
top, bottom = layout.split(frame.area)
frame.render_widget(widget1, top)
frame.render_widget(widget2, bottom)
```

The `Layout#split(rect)` method returns an array of `Rect` objects, one for
each constraint.

## Constraint types

A `Constraint` specifies the size of one slot in a layout. ratatui-rb provides
six constraint types:

- **`Constraint.length(cells)`**: Allocate exactly `cells` cells, regardless of
  window size. Example: `Constraint.length(10)` reserves 10 columns (horizontal
  layout) or 10 rows (vertical layout).

- **`Constraint.percentage(percent)`**: Allocate a percentage of the available
  space. Example: `Constraint.percentage(50)` takes 50% of the parent area.

- **`Constraint.ratio(numerator, denominator)`**: Allocate a rational fraction.
  Example: `Constraint.ratio(1, 3)` takes 1/3 of the parent area.

- **`Constraint.min(cells)`**: Allocate space, but never smaller than `cells`.
  If combined with `percentage` or `ratio`, the component shrinks down to (but
  not below) the minimum.

- **`Constraint.max(cells)`**: Allocate space, but never larger than `cells`.
  Complements `min`.

- **`Constraint.fill(factor)`**: Fill remaining space proportionally. If multiple
  constraints use `fill`, they split excess space according to their factors.
  Example: `Constraint.fill(1)` and `Constraint.fill(2)` split leftover space
  in a 1:2 ratio.

### Mixing constraints

Constraints work together. The layout solver (powered by the Cassowary algorithm)
computes sizes that satisfy as many constraints as possible:

```ruby
layout = Ratatui::Layout.horizontal([
  Ratatui::Constraint.length(10),
  Ratatui::Constraint.percentage(70),
  Ratatui::Constraint.min(5)
])
areas = layout.split(frame.area)
# areas[0] is exactly 10 cells wide
# areas[1] is 70% of the original width
# areas[2] is the remainder, but at least 5 cells
```

**Tip:** To prevent the last slot from absorbing all remaining space, add
`Constraint.min(0)` as the final constraint:

```ruby
layout = Ratatui::Layout.horizontal([
  Ratatui::Constraint.percentage(50),
  Ratatui::Constraint.percentage(50),
  Ratatui::Constraint.min(0)  # don't fill the gap
])
```

## Layout direction

Use `Layout.vertical(constraints)` or `Layout.horizontal(constraints)` for
convenience, or build manually with `Layout.new(direction, constraints)`:

```ruby
# These are equivalent
v1 = Ratatui::Layout.vertical([C.length(5), C.min(0)])
v2 = Ratatui::Layout.new(:vertical, [C.length(5), C.min(0)])

# And for horizontal
h1 = Ratatui::Layout.horizontal([C.percentage(50), C.percentage(50)])
h2 = Ratatui::Layout.new(:horizontal, [C.percentage(50), C.percentage(50)])
```

## Flex and spacing

After constraints are resolved, excess space is distributed according to the
**flex mode**. By default (`flex: :legacy`), excess space fills the last slot.
Other modes align or distribute the items differently:

- **`:legacy`**: Excess space goes into the last slot (default).
- **`:start`**: Items align to the start; excess space is empty at the end.
- **`:end`**: Items align to the end; excess space is empty at the start.
- **`:center`**: Items center; excess space divides evenly on both sides.
- **`:space_between`**: Excess space distributes evenly between items.
- **`:space_around`**: Excess space distributes around each item (half on sides).
- **`:space_evenly`**: Excess space distributes evenly everywhere (like flexbox).

Set the flex mode on a layout:

```ruby
layout = Ratatui::Layout.horizontal([
  Ratatui::Constraint.length(20),
  Ratatui::Constraint.length(20)
]).flex(:center)  # center the two 20-cell items

areas = layout.split(frame.area)  # 80-cell wide frame
# areas[0] starts at column 20 (10 cells padding)
# areas[1] spans columns 40-59
# (10 cells padding on the right)
```

Add gaps between items with `spacing(cells)`:

```ruby
layout = Ratatui::Layout.horizontal([
  Ratatui::Constraint.length(10),
  Ratatui::Constraint.length(10),
  Ratatui::Constraint.length(10)
]).spacing(2)

areas = layout.split(frame.area)
# areas[0]: 10 cells
# (2-cell gap)
# areas[1]: 10 cells
# (2-cell gap)
# areas[2]: 10 cells
```

## Margin and padding

Use `margin(cells)` to inset a layout uniformly, or `horizontal_margin` and
`vertical_margin` for fine control:

```ruby
layout = Ratatui::Layout.vertical([
  Ratatui::Constraint.percentage(50),
  Ratatui::Constraint.percentage(50)
]).margin(2)  # 2 cells inset on all sides

areas = layout.split(frame.area)
# each rect is shrunk inward by 2 cells
```

## Nesting layouts

Layouts can nest: split one area into sub-areas, then split those further. This
is how you build complex multi-pane UIs:

```ruby
# Outer layout: header, body, footer
outer = Ratatui::Layout.vertical([
  Ratatui::Constraint.length(3),    # header
  Ratatui::Constraint.fill(1),       # body (flex)
  Ratatui::Constraint.length(1)      # footer
])
header_area, body_area, footer_area = outer.split(frame.area)

# Inner layout: split the body into left sidebar and main content
inner = Ratatui::Layout.horizontal([
  Ratatui::Constraint.percentage(25),  # left sidebar
  Ratatui::Constraint.percentage(75)   # main content
])
left_area, right_area = inner.split(body_area)

# Now render widgets into each area
frame.render_widget(header_widget, header_area)
frame.render_widget(sidebar_widget, left_area)
frame.render_widget(content_widget, right_area)
frame.render_widget(footer_widget, footer_area)
```

## Complete example

Here's a simple app that splits the screen into a 4-line header, a flexible
body, and a 1-line footer, with the body further divided into a left panel
(30%) and main area (70%):

```ruby
require "ratatui"

terminal = Ratatui::Terminal.new

loop do
  terminal.draw do |frame|
    C = Ratatui::Constraint
    W = Ratatui::Widgets

    # Outer vertical split
    outer = Ratatui::Layout.vertical([
      C.length(4),    # header
      C.fill(1),      # body
      C.length(1)     # footer
    ])
    header_area, body_area, footer_area = outer.split(frame.area)

    # Inner horizontal split (body only)
    inner = Ratatui::Layout.horizontal([
      C.percentage(30),
      C.percentage(70)
    ])
    left_area, right_area = inner.split(body_area)

    # Render widgets
    frame.render_widget(
      W::Paragraph.new("Header").block(W::Block.bordered),
      header_area
    )
    frame.render_widget(
      W::Paragraph.new("Left").block(W::Block.bordered),
      left_area
    )
    frame.render_widget(
      W::Paragraph.new("Main").block(W::Block.bordered),
      right_area
    )
    frame.render_widget(
      W::Paragraph.new("Footer"),
      footer_area
    )
  end

  if Ratatui::Events.poll(100)
    event = Ratatui::Events.read
    break if event[:type] == :key && event[:key] == "q"
  end
ensure
  terminal.close
end
```

## Recipe: centering a widget

To center a widget in a box, use `:center` flex with fixed-size constraints:

```ruby
# Center a 30-wide, 10-tall widget on the screen
layout = Ratatui::Layout.vertical([
  Ratatui::Constraint.length(10)
]).flex(:center)
vertical_areas = layout.split(frame.area)
center_area = vertical_areas[0]

layout = Ratatui::Layout.horizontal([
  Ratatui::Constraint.length(30)
]).flex(:center)
horizontal_areas = layout.split(center_area)
final_area = horizontal_areas[0]

frame.render_widget(my_widget, final_area)
```

The outer layout centers vertically; the inner layout centers horizontally.

## See also

- [Rendering](rendering.md) — the draw loop and how widgets render.
- [Widgets](widgets.md) — the widgets you can fill areas with.
- [Event Handling](event-handling.md) — responding to user input.
