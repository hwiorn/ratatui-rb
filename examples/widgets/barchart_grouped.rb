# frozen_string_literal: true

# Port of ratatui-widgets/examples/barchart-grouped.rs — grouped bars.

require_relative "../example_helper"

S = Ratatui::Style
W = Ratatui::Widgets

COMPANIES = [["BITE", :blue], ["TART", :white], ["BAKE", :light_red]].freeze
REVENUES = [
  ["Jan", [8500, 6500, 7000]],
  ["Feb", [9000, 7500, 8500]],
  ["Mar", [9500, 4500, 8200]],
  ["Apr", [6300, 4000, 5000]],
].freeze

def grouped_barchart(direction, bar_width)
  chart = W::BarChart.new([]).bar_gap(0).bar_width(bar_width).group_gap(2).direction(direction)
  REVENUES.each do |period, values|
    bars = COMPANIES.each_with_index.map do |(label, color), i|
      W::Bar.new(values[i])
            .label(label)
            .text_value(format("%.1fM", values[i] / 1000.0))
            .style(S.new.fg(color))
            .value_style(S.new.fg(:black).bg(color))
    end
    group = W::BarGroup.new(bars).label(Ratatui::Line.raw(period).centered)
    chart = chart.data(group)
  end
  chart
end

view = lambda do |frame|
  top, main = Ratatui::Layout.vertical(
    [Ratatui::Constraint.length(1), Ratatui::Constraint.fill(1)]
  ).spacing(1).split(frame.area)

  left, right = Ratatui::Layout.horizontal(
    Array.new(2) { Ratatui::Constraint.fill(1) }
  ).spacing(1).split(main)

  title = Ratatui::Line.new([
    Ratatui::Span.styled("BarChart Widget (Grouped)", S.new.add_modifier(:bold)),
    Ratatui::Span.raw(" (Press 'q' to quit)"),
  ]).centered
  frame.render_widget(title, top)

  frame.render_widget(grouped_barchart(:vertical, 6), left)
  frame.render_widget(grouped_barchart(:horizontal, 1), right)
end

ExampleHelper.run(view: view)
