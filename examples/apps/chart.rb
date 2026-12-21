# frozen_string_literal: true

# Port of ratatui examples/apps/chart — an animated line chart plus a bar-graph
# chart and a two-point line chart. q quits. (hidden_legend_constraints is not
# bound; Frame#count animation is driven by a tick counter.)

require_relative "../example_helper"

S = Ratatui::Style
W = Ratatui::Widgets

state = { phase: 0.0 }

def sin_series(phase, scale)
  (0..200).map { |i| x = i * 0.1; [x, Math.sin(x * scale + phase)] }
end

def animated_chart(phase)
  datasets = [
    W::Dataset.new.name("data2").marker(:dot).style(S.new.fg(:cyan)).data(sin_series(phase, 1.0)),
    W::Dataset.new.name("data3").marker(:braille).style(S.new.fg(:yellow)).data(sin_series(phase, 0.5)),
  ]
  W::Chart.new(datasets)
          .block(W::Block.bordered.title("Animated"))
          .x_axis(W::Axis.new.bounds(0.0, 20.0).labels(%w[0 10 20]).style(S.new.fg(:gray)))
          .y_axis(W::Axis.new.bounds(-1.0, 1.0).labels(%w[-1 0 1]).style(S.new.fg(:gray)))
end

def bar_graph
  data = (0..10).map { |i| [i.to_f, (i * 9).to_f] }
  W::Chart.new([W::Dataset.new.marker(:half_block).graph_type(:bar).style(S.new.fg(:blue)).data(data)])
          .block(W::Block.bordered.title("Bar graph"))
          .x_axis(W::Axis.new.bounds(0.0, 10.0).labels(%w[0 5 10]))
          .y_axis(W::Axis.new.bounds(0.0, 100.0).labels(%w[0 50 100]))
end

def line_chart
  W::Chart.new([
    W::Dataset.new.name("2 points").marker(:braille).graph_type(:line)
              .style(S.new.fg(:magenta)).data([[1.0, 1.0], [4.0, 4.0]]),
  ]).block(W::Block.bordered.title("Line")).x_axis(W::Axis.new.bounds(0.0, 5.0))
    .y_axis(W::Axis.new.bounds(0.0, 5.0))
end

view = lambda do |frame|
  top, bottom = Ratatui::Layout.vertical(Array.new(2) { Ratatui::Constraint.fill(1) }).split(frame.area)
  left, right = Ratatui::Layout.horizontal(Array.new(2) { Ratatui::Constraint.fill(1) }).split(bottom)
  frame.render_widget(animated_chart(state[:phase]), top)
  frame.render_widget(bar_graph, left)
  frame.render_widget(line_chart, right)
end

tick = -> { state[:phase] += 0.1 }

ExampleHelper.run(view: view, tick: tick)
