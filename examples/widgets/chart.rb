# frozen_string_literal: true

# Port of ratatui-widgets/examples/chart.rs — two datasets (line + area).
# (Dataset#fill_to_y is not bound; the Area graph still renders.)

require_relative "../example_helper"

S = Ratatui::Style
W = Ratatui::Widgets

UPWARD = [[0, 10], [1, 14], [2, 12], [3, 15], [4, 12.5], [5, 16],
          [6, 13], [7, 18], [8, 17], [9, 19], [10, 20]].freeze
DOWNWARD = [[0, 10], [1, 8], [2, 8.5], [3, 6], [4, 7], [5, 5],
            [6, 5.5], [7, 4], [8, 3.5], [9, 1.5], [10, 2.5]].freeze

view = lambda do |frame|
  top, main = Ratatui::Layout.vertical(
    [Ratatui::Constraint.length(1), Ratatui::Constraint.fill(1)]
  ).spacing(1).split(frame.area)

  title = Ratatui::Line.new([
    Ratatui::Span.styled("Chart Widget", S.new.add_modifier(:bold)),
    Ratatui::Span.raw(" (Press 'q' to quit)"),
  ]).centered
  frame.render_widget(title, top)

  upward = W::Dataset.new.name("Stonks").marker(:braille).graph_type(:line)
                     .style(S.new.fg(:blue)).data(UPWARD.map { |x, y| [x.to_f, y.to_f] })
  downward = W::Dataset.new.name("Not stonks").marker(:braille).graph_type(:area)
                       .style(S.new.fg(:red)).data(DOWNWARD.map { |x, y| [x.to_f, y.to_f] })

  x_axis = W::Axis.new.title(Ratatui::Span.styled("Hustle", S.new.fg(:blue)))
                  .bounds(0.0, 10.0).labels(%w[0% 50% 100%])
  y_axis = W::Axis.new.title(Ratatui::Span.styled("Profit", S.new.fg(:blue)))
                  .bounds(0.0, 20.0).labels(%w[0 10 20])

  chart = W::Chart.new([downward, upward]).x_axis(x_axis).y_axis(y_axis)
  frame.render_widget(chart, main)
end

ExampleHelper.run(view: view)
