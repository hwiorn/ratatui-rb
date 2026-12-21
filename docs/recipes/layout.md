# Layout Recipes

Practical solutions for dividing the screen and positioning widgets using `Layout` and `Constraint`.

## Center a Widget

**Problem:** You want to place a widget in the middle of the screen or a rectangular area.

**Solution:** Calculate the centered region using horizontal and vertical `Layout` with percentage constraints.

```ruby
# Center a widget both horizontally and vertically
def centered(area, pct_w, pct_h)
  middle = Ratatui::Layout.horizontal([
    Ratatui::Constraint.percentage((100 - pct_w) / 2),
    Ratatui::Constraint.percentage(pct_w),
    Ratatui::Constraint.percentage((100 - pct_w) / 2),
  ]).split(area)[1]

  Ratatui::Layout.vertical([
    Ratatui::Constraint.percentage((100 - pct_h) / 2),
    Ratatui::Constraint.percentage(pct_h),
    Ratatui::Constraint.percentage((100 - pct_h) / 2),
  ]).split(middle)[1]
end

# In your draw loop:
terminal.draw do |frame|
  centered_area = centered(frame.area, 60, 40)  # 60% width, 40% height
  popup = Ratatui::Widgets::Paragraph.new("Centered dialog")
    .block(Ratatui::Widgets::Block.bordered.title("Alert"))
  frame.render_widget(popup, centered_area)
end
```

## Grid Layout

**Problem:** You want to arrange widgets in a uniform grid (e.g., 4×3).

**Solution:** Split the area into rows with vertical constraints, then split each row into columns with horizontal constraints.

```ruby
def create_grid(area, rows, cols)
  row_height = Ratatui::Constraint.ratio(1, rows)
  col_width = Ratatui::Constraint.ratio(1, cols)

  row_layout = Ratatui::Layout.vertical(Array.new(rows) { row_height })
  col_layout = Ratatui::Layout.horizontal(Array.new(cols) { col_width })

  grid = []
  row_layout.split(area).each do |row_area|
    grid << col_layout.split(row_area)
  end
  grid
end

# In your draw loop:
terminal.draw do |frame|
  grid = create_grid(frame.area, 2, 2)

  grid.each_with_index do |row, r|
    row.each_with_index do |cell, c|
      label = Ratatui::Widgets::Paragraph.new("Area #{r * 2 + c + 1}")
        .block(Ratatui::Widgets::Block.bordered)
        .alignment(:center)
      frame.render_widget(label, cell)
    end
  end
end
```

## Dynamic Split with Constraints

**Problem:** You want to split the screen where one section has fixed height and others fill remaining space.

**Solution:** Use a mix of `Constraint.length()`, `Constraint.percentage()`, and `Constraint.fill()`.

```ruby
terminal.draw do |frame|
  # Create a header (3 lines), flexible body, footer (2 lines)
  header, body, footer = Ratatui::Layout.vertical([
    Ratatui::Constraint.length(3),
    Ratatui::Constraint.fill(1),
    Ratatui::Constraint.length(2),
  ]).split(frame.area)

  frame.render_widget(
    Ratatui::Widgets::Paragraph.new("Header")
      .block(Ratatui::Widgets::Block.bordered),
    header
  )

  frame.render_widget(
    Ratatui::Widgets::Paragraph.new("Main content fills available space")
      .block(Ratatui::Widgets::Block.bordered),
    body
  )

  frame.render_widget(
    Ratatui::Widgets::Paragraph.new("Footer"),
    footer
  )
end
```

## See also

- [Rendering](../concepts/rendering.md) — The draw cycle and Frame
- [Widgets](../concepts/widgets.md) — Available widgets to render
- [Reference: Layout](../README.md#layout) — Constraint types and methods
