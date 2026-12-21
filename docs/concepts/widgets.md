# Widgets

Widgets are the building blocks of ratatui-rb user interfaces. They represent interactive and
display elements — text, lists, tables, charts, progress indicators, and more. Widgets are used to
compose and style the terminal interface. They can be combined and nested to create complex UIs,
and can be easily customized to suit the needs of your application.

## Immutable widget builders

All widgets in ratatui-rb are **immutable value objects**. Each setter returns a new widget, enabling
**method chaining**:

```ruby
gauge = Ratatui::Widgets::Gauge.new
          .ratio(0.5)
          .label("Loading")
          .block(Ratatui::Widgets::Block.bordered.title("Progress"))
```

This design makes widgets safe to build incrementally and reason about — a widget built at one step
cannot be accidentally mutated by code elsewhere.

## Rendering widgets

You render widgets inside the `terminal.draw` block using one of two methods on `Frame`:

### Stateless widgets: `frame.render_widget`

Most widgets are stateless — their appearance is entirely determined by their configuration:

```ruby
terminal.draw do |frame|
  paragraph = Ratatui::Widgets::Paragraph.new("Hello, world!")
                                         .centered
                                         .style(Ratatui::Style.new.fg(:yellow))
  frame.render_widget(paragraph, frame.area)
end
```

`render_widget` accepts any of:
- A widget instance (`Paragraph`, `Gauge`, `Block`, etc.)
- A `Ratatui::Text`, `Ratatui::Line`, or `Ratatui::Span` (rendered as a paragraph)
- A `String` (rendered as a paragraph)

### Stateful widgets: `frame.render_stateful_widget`

Some widgets manage interactive state — selection, scroll position, or focus — across frames.
For these, you create a state object, pass it each frame, and update it in response to user input:

```ruby
list_state = Ratatui::Widgets::ListState.new
list_state.select(0)

terminal.draw do |frame|
  items = %w[alpha beta gamma].map { |s| Ratatui::Widgets::ListItem.new(s) }
  list = Ratatui::Widgets::List.new(items).highlight_symbol("> ")
  frame.render_stateful_widget(list, frame.area, list_state)
end

# On user input:
if event[:key] == :down
  list_state.select_next
elsif event[:key] == :up
  list_state.select_previous
end
```

The state object persists across frames and holds selections, offsets, and focus information.

## Widget catalog

| Widget | Purpose | Stateful? |
|--------|---------|-----------|
| **[Block](#block)** | Borders, titles, padding — typically wraps other widgets | No |
| **[Paragraph](#paragraph)** | Styled, wrapped, scrollable text | No |
| **[List](#list)** | Vertical list with optional selection and highlights | Yes |
| **[Table](#table)** | Grid of rows/columns with cell and row selection | Yes |
| **[Tabs](#tabs)** | Horizontal tab bar with selection | No |
| **[Gauge](#gauge)** | Multi-line progress bar | No |
| **[LineGauge](#linegauge)** | Single-line progress indicator | No |
| **[BarChart](#barchart)** | Vertical or horizontal bars with labels | No |
| **[Sparkline](#sparkline)** | Compact single-line data sparkline | No |
| **[Chart](#chart)** | XY plots: line, scatter, bar, area graphs | No |
| **[Canvas](#canvas)** | Drawing surface: lines, rectangles, circles, shapes | No |
| **[Scrollbar](#scrollbar)** | Visual scrollbar for scrollable regions | Yes |
| **[Calendar](#calendar)** | Month calendar with day highlighting | No |
| **[Clear](#clear)** | Blanks cells (useful to erase over previous renders) | No |
| **[Fill](#fill)** | Fills area with repeated symbol | No |
| **[Logo](#logo)** | Ratatui logo (tiny or small) | No |
| **[Mascot](#mascot)** | Ratatui mascot character | No |

---

## Block

A block is a rectangular border with optional titles, padding, and shadow. Blocks are usually
wrapped *around* other widgets to frame them:

```ruby
block = Ratatui::Widgets::Block.bordered
          .title("Settings")
          .title_bottom("Press q to exit")
          .padding(1, 2, 1, 2)

paragraph = Ratatui::Widgets::Paragraph.new("Your content here")
              .block(block)
```

**Key constructors:**
- `Block.new` — empty block (no borders)
- `Block.bordered` — all borders enabled
- `block.borders(:top, :bottom)` — specific borders (symbol or array)
- `block.border_type(:rounded)` — border character style (`:plain`, `:rounded`, `:double`, `:thick`, etc.)
- `block.title(str)` — top-left title
- `block.title_bottom(str)` — bottom-left title
- `block.padding(left, right, top, bottom)` — inset the inner area
- `block.shadow(Shadow.overlay)` — drop shadow effect (optional)

The inner area (excluding borders and padding) can be retrieved via `block.inner(rect)`.

## Paragraph

A paragraph renders a block of text, optionally wrapped, aligned, styled, and scrolled:

```ruby
text = Ratatui::Text.new([
  Ratatui::Line.new("First line"),
  Ratatui::Line.new("Second line"),
])
paragraph = Ratatui::Widgets::Paragraph.new(text)
              .alignment(:center)
              .wrap(true)
              .scroll(10, 5)  # vertical, horizontal offset
              .block(Ratatui::Widgets::Block.bordered.title("Text"))
```

**Key constructors:**
- `Paragraph.new(text_or_string)` — accepts `Text`, `Line`, `Span`, or `String`
- `paragraph.alignment(:left | :center | :right)`
- `paragraph.wrap(true)` — enable word-wrap
- `paragraph.scroll(vertical_offset, horizontal_offset)` — pan within content
- `paragraph.block(block)` — wrap in a border/title
- `paragraph.style(style)` — apply global style to all text

## List

A vertical list displays items with optional selection highlighting and scrolling:

```ruby
items = ["Apple", "Banana", "Cherry"].map { |s| Ratatui::Widgets::ListItem.new(s) }
list = Ratatui::Widgets::List.new(items)
         .highlight_symbol("> ")
         .highlight_style(Ratatui::Style.new.fg(:cyan).add_modifier(:bold))
         .block(Ratatui::Widgets::Block.bordered.title("Fruits"))

list_state = Ratatui::Widgets::ListState.new
list_state.select(0)

terminal.draw do |frame|
  frame.render_stateful_widget(list, frame.area, list_state)
end
```

**Constructors & state methods:**
- `List.new(items)` — array of `ListItem`
- `list.highlight_symbol(str)` — prefix for selected item
- `list.highlight_style(style)` — style of selected item
- `list.highlight_spacing(:always | :when_selected | :never)` — when to show symbol
- `list_state.select(index)` — set selection (nil to deselect)
- `list_state.select_next()`, `select_previous()`, `select_first()`, `select_last()`

## Table

A grid-based table with row and column selection, optional header/footer, and style overrides:

```ruby
header = Ratatui::Widgets::Row.new(["Name", "Age", "City"])
                               .style(Ratatui::Style.new.fg(:white).add_modifier(:bold))
rows = [
  Ratatui::Widgets::Row.new(["Alice", "30", "NYC"]),
  Ratatui::Widgets::Row.new(["Bob", "25", "LA"]),
]
widths = [
  Ratatui::Constraint.percentage(30),
  Ratatui::Constraint.percentage(10),
  Ratatui::Constraint.percentage(60),
]

table = Ratatui::Widgets::Table.new(rows, widths)
          .header(header)
          .column_spacing(2)
          .row_highlight_style(Ratatui::Style.new.fg(:cyan).add_modifier(:reversed))
          .block(Ratatui::Widgets::Block.bordered.title("Data"))

table_state = Ratatui::Widgets::TableState.new
table_state.select(0)

terminal.draw do |frame|
  frame.render_stateful_widget(table, frame.area, table_state)
end
```

**Constructors & state methods:**
- `Table.new(rows, widths)` — array of `Row`, array of `Constraint` for column sizing
- `table.header(row)` — sticky header row
- `table.footer(row)` — sticky footer row
- `table.row_highlight_style(style)`, `column_highlight_style(style)`, `cell_highlight_style(style)`
- `table_state.select(index)`, `select_column(index)` — row and column selection
- `table_state.select_next()`, `select_previous()`, `select_next_column()`, `select_previous_column()`, etc.

## Tabs

A horizontal tab bar with selection:

```ruby
tabs = Ratatui::Widgets::Tabs.new(["Home", "Settings", "Help"])
         .select(1)  # select "Settings"
         .divider(" | ")
         .padding("<", ">")
         .highlight_style(Ratatui::Style.new.fg(:yellow).add_modifier(:bold))
         .block(Ratatui::Widgets::Block.bordered)

frame.render_widget(tabs, frame.area)
```

**Constructors:**
- `Tabs.new(titles)` — array of `String`, `Span`, or `Line`
- `tabs.select(index)` — initially selected tab
- `tabs.divider(str)` — separator between tabs
- `tabs.padding(left_str, right_str)` — wrap each tab label

## Gauge

A progress bar displayed as a filled/unfilled block in multiple rows:

```ruby
gauge = Ratatui::Widgets::Gauge.new
          .ratio(0.75)
          .label("75%")
          .gauge_style(Ratatui::Style.new.fg(:green))
          .block(Ratatui::Widgets::Block.bordered.title("Download"))

frame.render_widget(gauge, frame.area)
```

**Constructors:**
- `Gauge.new`
- `gauge.ratio(0.0..1.0)` — progress as float
- `gauge.percent(0..100)` — progress as integer percent
- `gauge.label(str)` — text label (often shown in the filled area)
- `gauge.use_unicode(true)` — use block characters instead of `#`

## LineGauge

A single-line progress indicator:

```ruby
line_gauge = Ratatui::Widgets::LineGauge.new
               .ratio(0.5)
               .label("50%")
               .filled_style(Ratatui::Style.new.fg(:green))
               .unfilled_style(Ratatui::Style.new.fg(:gray))

frame.render_widget(line_gauge, frame.area)
```

**Constructors:**
- `LineGauge.new`
- `line_gauge.ratio(0.0..1.0)` — progress
- `line_gauge.label(str)` — label
- `line_gauge.filled_style(style)`, `unfilled_style(style)`

## BarChart

Displays one or more bars, optionally grouped, with labels and values:

```ruby
bars = [
  Ratatui::Widgets::Bar.new(42).label("Q1"),
  Ratatui::Widgets::Bar.new(58).label("Q2"),
  Ratatui::Widgets::Bar.new(35).label("Q3"),
]
chart = Ratatui::Widgets::BarChart.new(bars)
          .max(100)
          .bar_width(7)
          .bar_gap(1)
          .bar_style(Ratatui::Style.new.fg(:cyan))
          .block(Ratatui::Widgets::Block.bordered.title("Revenue"))

frame.render_widget(chart, frame.area)
```

**Constructors:**
- `BarChart.new(bars)` — array of `Bar`
- `bar_chart.data(group)` — add a `BarGroup` (multi-series)
- `bar_chart.max(n)` — scale limit
- `bar_chart.bar_width(n)`, `bar_gap(n)`, `group_gap(n)` — spacing
- `bar_chart.direction(:vertical | :horizontal)`

## Sparkline

A compact single-line chart of data values:

```ruby
data = [1, 3, 5, 2, 8, 4, 7, 6, 5, 9, 2]
sparkline = Ratatui::Widgets::Sparkline.new
              .data(data)
              .max(10)
              .style(Ratatui::Style.new.fg(:green))
              .block(Ratatui::Widgets::Block.bordered.title("Activity"))

frame.render_widget(sparkline, frame.area)
```

**Constructors:**
- `Sparkline.new`
- `sparkline.data(array)` — array of integers
- `sparkline.max(n)` — scale limit (auto-detected if not set)
- `sparkline.direction(:left_to_right | :right_to_left)`

## Chart

An XY plot displaying one or more datasets as lines, scatter, bar, or area graphs:

```ruby
dataset1 = Ratatui::Widgets::Dataset.new
             .name("sin(x)")
             .marker(:dot)
             .graph_type(:line)
             .style(Ratatui::Style.new.fg(:cyan))
             .data([[0.0, 0.0], [1.0, 0.84], [2.0, 0.91]])

x_axis = Ratatui::Widgets::Axis.new
           .bounds(0.0, 2.0)
           .labels(["0", "1", "2"])
           .style(Ratatui::Style.new.fg(:gray))

y_axis = Ratatui::Widgets::Axis.new
           .bounds(0.0, 1.0)
           .labels(["0", "0.5", "1"])

chart = Ratatui::Widgets::Chart.new([dataset1])
          .x_axis(x_axis)
          .y_axis(y_axis)
          .legend_position(:top_right)
          .block(Ratatui::Widgets::Block.bordered.title("Function"))

frame.render_widget(chart, frame.area)
```

**Constructors:**
- `Chart.new(datasets)` — array of `Dataset`
- `chart.x_axis(axis)`, `y_axis(axis)`
- `chart.legend_position(:top_left | :top_right | :bottom_left | :bottom_right | nil)`
- `Dataset.new.marker(:dot | :block | :bar | :braille | :half_block)`
- `dataset.graph_type(:scatter | :line | :bar | :area)`

## Canvas

A drawing surface mapping a coordinate space to cells. Draw lines, rectangles, circles, and points:

```ruby
shapes = [
  Ratatui::Widgets::Shape.line(0.0, 0.0, 10.0, 10.0, :red),
  Ratatui::Widgets::Shape.rectangle(2.0, 2.0, 5.0, 3.0, :blue),
  Ratatui::Widgets::Shape.circle(5.0, 5.0, 2.0, :green),
]

canvas = Ratatui::Widgets::Canvas.new
           .x_bounds(0.0, 10.0)
           .y_bounds(0.0, 10.0)
           .marker(:half_block)
           .background_color(:black)
           .shapes(shapes)
           .block(Ratatui::Widgets::Block.bordered.title("Drawing"))

frame.render_widget(canvas, frame.area)
```

**Constructors:**
- `Canvas.new`
- `canvas.x_bounds(min, max)`, `y_bounds(min, max)` — coordinate space
- `canvas.marker(:dot | :block | :bar | :braille | :half_block)` — drawing character
- `canvas.shapes(array)` — array of `Shape`
- `Shape.line(x1, y1, x2, y2, color)`
- `Shape.rectangle(x, y, width, height, color)`
- `Shape.circle(x, y, radius, color)`
- `Shape.points(coords_array, color)` — array of [x, y] pairs
- `Shape.map(:low | :high, color)` — world map at given resolution

## Scrollbar

A visual scrollbar rendered alongside a scrollable region (stateful):

```ruby
scrollbar = Ratatui::Widgets::Scrollbar.new(:vertical_right)
              .style(Ratatui::Style.new.fg(:gray))
              .thumb_style(Ratatui::Style.new.fg(:cyan))

scroll_state = Ratatui::Widgets::ScrollbarState.new(content_length)
scroll_state.position(current_scroll_offset)

terminal.draw do |frame|
  frame.render_stateful_widget(scrollbar, frame.area, scroll_state)
end
```

**Constructors & state methods:**
- `Scrollbar.new(:vertical_right | :vertical_left | :horizontal_bottom | :horizontal_top)`
- `scrollbar.thumb_style(style)`, `track_style(style)`, `begin_style(style)`, `end_style(style)`
- `ScrollbarState.new(content_length)` — total scrollable content
- `scroll_state.position(offset)` — current scroll position
- `scroll_state.next()`, `prev()`, `first()`, `last()`
- `scroll_state.viewport_content_length(n)` — visible area size

## Calendar

Displays a month calendar with optional day highlighting:

```ruby
calendar = Ratatui::Widgets::Calendar.new(2024, 6, 15)
             .add_event(2024, 6, 10, Ratatui::Style.new.fg(:red))
             .add_event(2024, 6, 25, Ratatui::Style.new.fg(:green))
             .show_weekdays_header(Ratatui::Style.new.add_modifier(:bold))
             .show_month_header(Ratatui::Style.new.add_modifier(:bold))
             .block(Ratatui::Widgets::Block.bordered)

frame.render_widget(calendar, frame.area)
```

**Constructors:**
- `Calendar.new(year, month, day)` — show this month, highlight day
- `calendar.add_event(year, month, day, style)` — highlight day with style
- `calendar.show_weekdays_header(style)`, `show_month_header(style)`, `show_surrounding(style)`

## Clear

Blanks (resets to background color) all cells it covers. Useful to erase a region before drawing
new content:

```ruby
# Render Clear first to erase, then render new widget
frame.render_widget(Ratatui::Widgets::Clear.new, area_to_erase)
frame.render_widget(new_widget, area_to_erase)
```

## Fill

Fills an area with a repeated symbol:

```ruby
fill = Ratatui::Widgets::Fill.new("·")
         .style(Ratatui::Style.new.fg(:gray))

frame.render_widget(fill, frame.area)
```

## Logo

Renders the Ratatui logo (tiny or small):

```ruby
logo = Ratatui::Widgets::Logo.tiny

frame.render_widget(logo, frame.area)
```

**Constructors:**
- `Logo.tiny`, `Logo.small`

## Mascot

Renders the Ratatui mascot character with optional eye state:

```ruby
mascot = Ratatui::Widgets::Mascot.new
           .set_eye(:red)  # :default or :red

frame.render_widget(mascot, frame.area)
```

---

## Block as a wrapper

A common pattern is to use `Block` to add borders and titles to other widgets:

```ruby
paragraph = Ratatui::Widgets::Paragraph.new("Content here")
              .block(Ratatui::Widgets::Block.bordered
                                            .title("Section")
                                            .title_bottom("Ctrl+C to exit"))

frame.render_widget(paragraph, frame.area)
```

All widgets that support a block use the `.block()` method:
- Paragraph, List, Table, Gauge, LineGauge, BarChart, Sparkline, Chart, Canvas, Scrollbar, Calendar, Tabs

## See also

- [Styling](styling.md) — text colors, modifiers, and styles.
- [Styling and Text](styling.md) — `Text`, `Line`, `Span`, and how to build styled text content.
- [Rendering](rendering.md) — the immediate-mode render loop and `Frame`.
- [Layout](layout.md) — split `frame.area` into regions for multiple widgets.
- [Event Handling](event-handling.md) — respond to keyboard and mouse input.
