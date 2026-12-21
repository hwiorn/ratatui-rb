# frozen_string_literal: true

# Port of ratatui-widgets/examples/barchart.rs — vertical and horizontal bars.

require_relative "../example_helper"

S = Ratatui::Style
W = Ratatui::Widgets

def colored_bars
  [
    W::Bar.new(30).label("Red").style(S.new.fg(:red)),
    W::Bar.new(20).label("Blue").style(S.new.fg(:blue)),
    W::Bar.new(15).label("Green").style(S.new.fg(:green)),
    W::Bar.new(10).label("Yellow").style(S.new.fg(:yellow)),
  ]
end

view = lambda do |frame|
  top, main = Ratatui::Layout.vertical(
    [Ratatui::Constraint.length(1), Ratatui::Constraint.fill(1)]
  ).spacing(1).split(frame.area)

  left, right = Ratatui::Layout.horizontal(
    [Ratatui::Constraint.length(28), Ratatui::Constraint.fill(1)]
  ).spacing(1).split(main)

  title = Ratatui::Line.new([
    Ratatui::Span.styled("BarChart Widget", S.new.add_modifier(:bold)),
    Ratatui::Span.raw(" (Press 'q' to quit)"),
  ]).centered
  frame.render_widget(title, top)

  # Vertical (default direction).
  frame.render_widget(W::BarChart.new(colored_bars).bar_width(6), left)

  # Horizontal.
  frame.render_widget(W::BarChart.new(colored_bars).direction(:horizontal).bar_width(3), right)
end

ExampleHelper.run(view: view)
