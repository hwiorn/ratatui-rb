# frozen_string_literal: true

# Port of ratatui examples/apps/gauge — four animated gauges. SPACE/Enter
# starts the animation, q quits. (Tailwind palette approximated.)

require_relative "../example_helper"

S = Ratatui::Style
W = Ratatui::Widgets

app = { running: false, progress: 0.0 }

view = lambda do |frame|
  header, gauges, footer = Ratatui::Layout.vertical([
    Ratatui::Constraint.length(2),
    Ratatui::Constraint.min(0),
    Ratatui::Constraint.length(1),
  ]).split(frame.area)

  frame.render_widget(
    W::Paragraph.new("Ratatui Gauge Example").style(S.new.add_modifier(:bold)).alignment(:center),
    header
  )
  frame.render_widget(
    W::Paragraph.new("Press SPACE/Enter to start, q to quit").alignment(:center),
    footer
  )

  g1, g2, g3, g4 = ExampleHelper.equal_rows(gauges, 4)
  pct = app[:progress].to_i
  ratio = app[:progress] / 100.0

  frame.render_widget(
    W::Gauge.new.gauge_style(S.new.fg(:red)).percent(pct).label("#{pct}%"),
    g1
  )
  frame.render_widget(
    W::Gauge.new.gauge_style(S.new.fg(:green)).ratio(ratio),
    g2
  )
  frame.render_widget(
    W::LineGauge.new.filled_style(S.new.fg(:blue)).unfilled_style(S.new.fg(:dark_gray)).ratio(ratio).label("Blue"),
    g3
  )
  frame.render_widget(
    W::Gauge.new.gauge_style(S.new.fg(Ratatui::Color.rgb(234, 88, 12))).ratio(ratio).use_unicode(true)
            .label(format("%.1f%%", app[:progress])),
    g4
  )
end

handle = lambda do |event|
  app[:running] = true if event[:type] == :key && [" ", :enter].include?(event[:key])
end

tick = lambda do
  app[:progress] = [app[:progress] + 1.0, 100.0].min if app[:running]
end

ExampleHelper.run(view: view, handle: handle, tick: tick)
