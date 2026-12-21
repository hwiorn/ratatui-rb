# frozen_string_literal: true

require "ratatui"

body = Array.new(10_000) { |i| "row #{i}: 가나다" }.join("\n")
base = Ratatui::Widgets::Paragraph.new(body)
area = Ratatui::Rect.new(0, 0, 40, 4)
buffer = Ratatui::Buffer.empty(area)
views = []
start = Process.clock_gettime(Process::CLOCK_MONOTONIC)
64.times do |i|
  view = base.scroll(i * 150, 0)
  views << view
  view.render(area, buffer)
end
elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - start

views.reverse_each.with_index do |view, i|
  buffer.reset
  view.render(area, buffer)
  abort "incorrect offset" unless buffer.lines.first.start_with?("row #{(63 - i) * 150}:")
end
puts format("64 retained views, 10,000 lines: %.3f ms", elapsed * 1_000)
