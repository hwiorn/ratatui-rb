# frozen_string_literal: true

# Port of ratatui-widgets/examples/gauge.rs — Gauge and LineGauge.
# (ratatui's custom filled/unfilled symbols are omitted — they require a
# 'static &str and are not bound; the default line symbols are used.)

require_relative "../example_helper"

S = Ratatui::Style
W = Ratatui::Widgets

view = lambda do |frame|
  top, first, second = Ratatui::Layout.vertical([
    Ratatui::Constraint.length(1),
    Ratatui::Constraint.max(2),
    Ratatui::Constraint.fill(1),
  ]).spacing(1).split(frame.area)

  title = Ratatui::Line.new([
    Ratatui::Span.styled("Gauge Widget", S.new.add_modifier(:bold)),
    Ratatui::Span.raw(" (Press 'q' to quit)"),
  ]).centered
  frame.render_widget(title, top)

  gauge = W::Gauge.new
                  .style(S.new.add_modifier(:bold))
                  .gauge_style(S.new.fg(:blue).bg(:black))
                  .label("Year Progress")
                  .percent(80)
  frame.render_widget(gauge, first)

  line_gauge = W::LineGauge.new
                           .filled_style(S.new.fg(:white).bg(:red).add_modifier(:bold))
                           .unfilled_style(S.new.fg(:gray).bg(:black))
                           .label("HP")
                           .ratio(0.42)
  frame.render_widget(line_gauge, second)
end

ExampleHelper.run(view: view)
