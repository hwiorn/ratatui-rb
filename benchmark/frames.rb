# frozen_string_literal: true

require "digest"
require "ratatui"

mode = ARGV.fetch(0, "explicit")
abort "usage: frames.rb [explicit|full]" unless %w[explicit full].include?(mode)
full = mode == "full"
w = Ratatui::Widgets
list = w::List.new(%w[a b])
table = w::Table.new([%w[a b]], [Ratatui::Constraint.length(2)] * 2)
cases = [
  "text", Ratatui::Span.raw("한글"), Ratatui::Line.raw("line"), Ratatui::Text.raw("text"),
  w::Block.new, w::Paragraph.new("text"), list, w::Tabs.new(%w[a b]),
  w::Gauge.new, w::LineGauge.new, w::Clear.new, table, w::Fill.new("#"),
  w::Logo.new(:tiny), w::Mascot.new, w::BarChart.new([w::Bar.new(3)]),
  w::Sparkline.new.data([1, 2]), w::Chart.new([]), w::Canvas.new, w::Calendar.new(2026, 6, 1),
  [list, w::ListState.new], [table, w::TableState.new],
  [w::Scrollbar.new(:vertical_right), w::ScrollbarState.new(10)]
]
terminal = Ratatui::Terminal.test(30, 16)
begin
  cases.each do |entry|
    widget, state = entry
    draw = lambda do
      terminal.draw do |frame|
        if full
          state ? frame.render_full(widget, state) : frame.render_full(widget)
        elsif state
          frame.render_stateful_widget(widget, frame.area, state)
        else
          frame.render_widget(widget, frame.area)
        end
      end
    end
    10.times { draw.call }
    expected = terminal.lines
    times, objects = Array.new(7) do
      before = GC.stat(:total_allocated_objects)
      start = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      100.times { draw.call }
      elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - start
      [elapsed * 10_000, (GC.stat(:total_allocated_objects) - before).fdiv(100)]
    end.transpose
    abort "unstable output" unless terminal.lines == expected
    puts format("%s %.3f %.2f %s", (state || widget).class, times.sort[3], objects.sort[3],
                Digest::SHA256.hexdigest(expected.join("\n")))
  end
ensure
  terminal.close
end
