# frozen_string_literal: true

# Port of ratatui examples/apps/calendar-explorer — a full-year calendar you can
# navigate. q quits, s cycles the style, n/p change month, hjkl move the date.

require "date"
require_relative "../example_helper"

S = Ratatui::Style
W = Ratatui::Widgets

STYLES = %i[default surrounding weekdays surrounding_weekdays month month_weekdays].freeze
app = { date: Date.today, style: 0 }

styled_calendar = lambda do |year, month, selected|
  cal = W::Calendar.new(year, month, 1)
  if selected.year == year && selected.month == month
    cal = cal.add_event(year, month, selected.day, S.new.fg(:red).add_modifier(:bold))
  end
  case STYLES[app[:style]]
  when :surrounding
    cal = cal.show_surrounding(S.new.add_modifier(:dim))
  when :weekdays
    cal = cal.show_weekdays_header(S.new.fg(:green).add_modifier(:bold))
  when :surrounding_weekdays
    cal = cal.show_surrounding(S.new.add_modifier(:dim)).show_weekdays_header(S.new.fg(:green))
  when :month
    cal = cal.show_month_header(S.new.add_modifier(:bold))
  when :month_weekdays
    cal = cal.show_month_header(S.new.add_modifier(:bold)).show_weekdays_header(S.new.fg(:green))
  end
  cal
end

view = lambda do |frame|
  header = Ratatui::Text.new([
    Ratatui::Line.new([Ratatui::Span.styled("Calendar Example", S.new.add_modifier(:bold))]),
    Ratatui::Line.raw("<q> Quit | <s> Style | <n/p> Month | <hjkl> Move"),
    Ratatui::Line.raw("Date: #{app[:date]} | Style: #{STYLES[app[:style]]}"),
  ]).centered

  text_area, area = Ratatui::Layout.vertical(
    [Ratatui::Constraint.length(3), Ratatui::Constraint.fill(1)]
  ).split(frame.area)
  frame.render_widget(header, text_area)

  year = app[:date].year
  rows = Ratatui::Layout.vertical(Array.new(4) { Ratatui::Constraint.ratio(1, 4) }).split(area)
  rows.each_with_index do |row, r|
    cols = Ratatui::Layout.horizontal(Array.new(3) { Ratatui::Constraint.ratio(1, 3) }).split(row)
    cols.each_with_index do |col, c|
      month = r * 3 + c + 1
      frame.render_widget(styled_calendar.call(year, month, app[:date]), col)
    end
  end
end

handle = lambda do |event|
  next unless event[:type] == :key

  case event[:key]
  when "s" then app[:style] = (app[:style] + 1) % STYLES.length
  when "n", :tab then app[:date] = app[:date] >> 1
  when "p", :back_tab then app[:date] = app[:date] << 1
  when "h", :left then app[:date] -= 1
  when "l", :right then app[:date] += 1
  when "j", :down then app[:date] += 7
  when "k", :up then app[:date] -= 7
  end
end

ExampleHelper.run(view: view, handle: handle)
