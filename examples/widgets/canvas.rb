# frozen_string_literal: true

# Port of ratatui-widgets/examples/canvas.rs — a world map with shapes.

require_relative "../example_helper"

S = Ratatui::Style
W = Ratatui::Widgets

view = lambda do |frame|
  top, main = Ratatui::Layout.vertical(
    [Ratatui::Constraint.length(1), Ratatui::Constraint.fill(1)]
  ).spacing(1).split(frame.area)

  title = Ratatui::Line.new([
    Ratatui::Span.styled("Canvas Widget", S.new.add_modifier(:bold)),
    Ratatui::Span.raw(" (Press 'q' to quit)"),
  ]).centered
  frame.render_widget(title, top)

  cities = [
    [2.3522, 48.8566],    # Paris
    [-122.3321, 47.6062], # Seattle
    [-79.3837, 43.6511],  # Toronto
    [32.8597, 39.9334],   # Ankara
  ]
  canvas = W::Canvas.new
                    .x_bounds(-180.0, 180.0)
                    .y_bounds(-90.0, 90.0)
                    .marker(:braille)
                    .shapes([
                      W::Shape.map(:high, :white),
                      W::Shape.line(0.0, 10.0, 10.0, 10.0, :blue),
                      W::Shape.rectangle(10.0, 20.0, 10.0, 10.0, :green),
                      W::Shape.points(cities, :red),
                    ])
  frame.render_widget(canvas, main)
end

ExampleHelper.run(view: view)
