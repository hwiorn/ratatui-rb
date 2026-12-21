# frozen_string_literal: true

# Port of ratatui-widgets/examples/line-gauge.rs — three animated LineGauges.
# SPACE starts/stops, 'r' resets, 'q' quits.

require_relative "../example_helper"

S = Ratatui::Style
W = Ratatui::Widgets

state = { progress: 0.0, running: true }

def line_gauge(ratio, filled, unfilled)
  W::LineGauge.new
              .ratio([[ratio, 0.0].max, 1.0].min)
              .filled_style(filled)
              .unfilled_style(unfilled)
              .label("")
end

view = lambda do |frame|
  header_area, main = Ratatui::Layout.vertical(
    [Ratatui::Constraint.length(3), Ratatui::Constraint.min(0)]
  ).split(frame.area)

  h1, h2 = Ratatui::Layout.vertical(
    [Ratatui::Constraint.length(1), Ratatui::Constraint.min(1)]
  ).split(header_area)
  frame.render_widget(
    Ratatui::Line.new([Ratatui::Span.styled("LineGauge Example", S.new.add_modifier(:bold))]).centered,
    h1
  )
  frame.render_widget(
    Ratatui::Line.raw("(Press SPACE to start/stop, 'r' to reset, 'q' to quit)").centered,
    h2
  )

  g1, g2, g3 = ExampleHelper.equal_rows(main, 3)
  r = state[:progress]
  frame.render_widget(line_gauge(r, S.new.fg(Ratatui::Color.indexed(149)), S.new.fg(Ratatui::Color.indexed(58))), g1)
  frame.render_widget(line_gauge(r, S.new.fg(:blue).bg(:white), S.new.fg(:gray)), g2)
  frame.render_widget(line_gauge(r, S.new.fg(:green).add_modifier(:bold), S.new.fg(:dark_gray)), g3)
end

handle = lambda do |event|
  next unless event[:type] == :key

  case event[:key]
  when " " then state[:running] = !state[:running]
  when "r" then state.merge!(progress: 0.0, running: false)
  end
end

tick = lambda do
  state[:progress] = [state[:progress] + 0.01, 1.0].min if state[:running]
end

ExampleHelper.run(view: view, handle: handle, tick: tick)
