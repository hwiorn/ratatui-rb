# frozen_string_literal: true

# Port of ratatui-widgets/examples/calendar.rs — two monthly calendars.

require_relative "../example_helper"

S = Ratatui::Style
W = Ratatui::Widgets

view = lambda do |frame|
  top, main = Ratatui::Layout.vertical(
    [Ratatui::Constraint.length(1), Ratatui::Constraint.fill(1)]
  ).spacing(1).split(frame.area)

  left, right = Ratatui::Layout.horizontal(
    Array.new(2) { Ratatui::Constraint.percentage(50) }
  ).spacing(1).split(main)

  title = Ratatui::Line.new([
    Ratatui::Span.styled("Calendar Widget", S.new.add_modifier(:bold)),
    Ratatui::Span.raw(" (Press 'q' to quit)"),
  ]).centered
  frame.render_widget(title, top)

  now = Time.now.utc
  current = W::Calendar.new(now.year, now.month, now.day)
                       .add_event(now.year, now.month, now.day, S.new.fg(:red).add_modifier(:bold))
                       .block(W::Block.new.padding(0, 0, 2, 0))
                       .show_month_header(S.new.add_modifier(:bold))
                       .show_weekdays_header(S.new.add_modifier(:italic))
  frame.render_widget(current, left)

  # Release date of the movie Ratatouille.
  styled = W::Calendar.new(2007, 6, 29)
                      .add_event(2007, 6, 29, S.new.fg(:blue).add_modifier(:italic))
                      .show_surrounding(S.new.add_modifier(:dim))
                      .show_month_header(S.new.add_modifier(:bold))
                      .show_weekdays_header(S.new.fg(:green).add_modifier(:bold))
                      .default_style(S.new.add_modifier(:bold).bg(Ratatui::Color.rgb(50, 50, 50)))
  frame.render_widget(styled, right)
end

ExampleHelper.run(view: view)
