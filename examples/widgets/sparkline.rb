# frozen_string_literal: true

# Port of ratatui-widgets/examples/sparkline.rs — two sparklines.
# (The sin wave animates via a tick counter in place of ratatui's Frame#count.)

require_relative "../example_helper"

S = Ratatui::Style
W = Ratatui::Widgets

state = { phase: 0.0 }

view = lambda do |frame|
  top, first, second, = Ratatui::Layout.vertical([
    Ratatui::Constraint.length(1),
    Ratatui::Constraint.max(2),
    Ratatui::Constraint.fill(1),
    Ratatui::Constraint.fill(1),
  ]).spacing(1).split(frame.area)

  title = Ratatui::Line.new([
    Ratatui::Span.styled("Sparkline Widget", S.new.add_modifier(:bold)),
    Ratatui::Span.raw(" (Press 'q' to quit)"),
  ]).centered
  frame.render_widget(title, top)

  data = ([1, 2, 3, 4, 5, 6, 7, 8, 9, 10] * [first.width, 1].max)
  frame.render_widget(
    W::Sparkline.new.data(data).max(10).direction(:left_to_right).style(S.new.fg(:cyan)),
    first
  )

  wave = (0...second.width).map { |v| ((Math.sin(v * 0.5 + state[:phase]) * 3.0 + 3.0) * 10.0).round }
  frame.render_widget(
    W::Sparkline.new
                .data(wave)
                .max(100)
                .direction(:right_to_left)
                .style(S.new.fg(:magenta).bg(:black))
                .absent_value_style(S.new.fg(:red))
                .absent_value_symbol("█"),
    second
  )
end

ExampleHelper.run(view: view, tick: -> { state[:phase] += 0.2 })
