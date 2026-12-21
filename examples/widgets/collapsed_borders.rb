# frozen_string_literal: true

# Port of ratatui-widgets/examples/collapsed-borders.rs — blocks whose borders
# collapse into each other via overlap spacing + merge_borders. Arrow keys
# select a pane (drawn last with a thick border); q quits.

require_relative "../example_helper"

S = Ratatui::Style
W = Ratatui::Widgets

selected = :top

view = lambda do |frame|
  title_area, blocks = Ratatui::Layout.vertical(
    [Ratatui::Constraint.length(1), Ratatui::Constraint.fill(1)]
  ).split(frame.area)

  title = Ratatui::Line.new([
    Ratatui::Span.styled("Block With Collapsed Borders", S.new.add_modifier(:bold)),
    Ratatui::Span.raw(" (Press 'q' to quit)"),
  ]).centered
  frame.render_widget(title, title_area)

  # Spacing.Overlap(1) is expressed as a negative spacing value.
  top, middle, bottom = Ratatui::Layout.vertical(
    Array.new(3) { Ratatui::Constraint.fill(1) }
  ).spacing(-1).split(blocks)
  left, right = Ratatui::Layout.horizontal(
    Array.new(2) { Ratatui::Constraint.fill(1) }
  ).spacing(-1).split(middle)

  panes = {
    top: [top, "Top Block"],
    left: [left, "Left Block"],
    right: [right, "Right Block"],
    bottom: [bottom, "Bottom Block"],
  }

  # Render the unselected panes first; merge_borders collapses adjacent borders.
  panes.each do |pane, (area, label)|
    next if pane == selected

    frame.render_widget(W::Block.bordered.merge_borders(:exact).title(label), area)
  end

  # Selected pane last, on top, with a thick yellow border.
  area, label = panes[selected]
  frame.render_widget(
    W::Block.bordered.merge_borders(:exact).border_type(:thick)
            .border_style(S.new.fg(:yellow)).title(label),
    area
  )
end

handle = lambda do |event|
  next unless event[:type] == :key

  case event[:key]
  when :up then selected = :top
  when :left then selected = :left
  when :right then selected = :right
  when :down then selected = :bottom
  end
end

ExampleHelper.run(view: view, handle: handle)
