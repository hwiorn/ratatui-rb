# frozen_string_literal: true

require "ratatui"
require "digest"
require "date"

w = Ratatui::Widgets
style = Ratatui::Style.new.bg(:blue)
calendar = w::Calendar.new(2026, 6, 1)
start = Date.new(2025, 1, 1)
1000.times do |i|
  day = start + i
  calendar = calendar.add_event(day.year, day.month, day.day, style)
end
sparkline = w::Sparkline.new.data(Array.new(100_000) { |i| i % 97 })
area = Ratatui::Rect.new(0, 0, 80, 10)
buffer = Ratatui::Buffer.empty(area)
[calendar, sparkline].each do |widget|
  samples = Array.new(11) do
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    100.times do
      buffer.reset
      widget.render(area, buffer)
    end
    (Process.clock_gettime(Process::CLOCK_MONOTONIC) - started) * 10_000
  end
  abort "empty output" if buffer.lines.join.strip.empty?
  puts format("%s %.3f %s", widget.class, samples.sort[5], Digest::SHA256.hexdigest(buffer.lines.join("\n")))
end
