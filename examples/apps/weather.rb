# frozen_string_literal: true

# Port of ratatui examples/apps/weather — a bar chart of 24 random hourly
# temperatures (uses Ruby's rand in place of the Rust `rand` crate).

require_relative "../example_helper"

S = Ratatui::Style
W = Ratatui::Widgets

temperatures = Array.new(24) { rand(50..89) }

def temperature_style(value)
  green = (255.0 * (1.0 - (value - 50) / 40.0)).to_i.clamp(0, 255)
  S.new.fg(Ratatui::Color.rgb(255, green, 0))
end

view = lambda do |frame|
  title, main = Ratatui::Layout.vertical(
    [Ratatui::Constraint.length(1), Ratatui::Constraint.fill(1)]
  ).spacing(1).split(frame.area)

  frame.render_widget(
    Ratatui::Line.new([Ratatui::Span.styled("Weather demo", S.new.add_modifier(:bold))]).centered,
    title
  )

  bars = temperatures.each_with_index.map do |temp, hour|
    W::Bar.new(temp)
          .label(format("%02d:00", hour))
          .text_value(format("%3d°", temp))
          .style(temperature_style(temp))
          .value_style(temperature_style(temp).add_modifier(:reversed))
  end
  chart = W::BarChart.new([]).data(W::BarGroup.new(bars)).bar_width(5)
  frame.render_widget(chart, main)
end

ExampleHelper.run(view: view)
