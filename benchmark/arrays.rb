# frozen_string_literal: true

require "ratatui"
require "objspace"

line = Ratatui::Line.new([Ratatui::Span.raw("가")] * 1000)
text = Ratatui::Text.new([Ratatui::Line.raw("가")] * 1000)
area = Ratatui::Rect.new(0, 0, 100, 10)
buffer = Ratatui::Buffer.empty(area)
layout = Ratatui::Layout.horizontal([Ratatui::Constraint.length(1)] * 32)
cases = {
  spans: -> { line.spans }, lines: -> { text.lines },
  cells: -> { buffer.content }, rects: -> { layout.split(area) }
}
cases.each do |name, operation|
  result = operation.call
  abort "wrong size: #{name}" unless result.size == (name == :rects ? 32 : 1000)
  samples = Array.new(11) do
    GC.start
    start = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    50.times { operation.call }
    (Process.clock_gettime(Process::CLOCK_MONOTONIC) - start) * 20_000
  end
  puts format("%s %.3f %d", name, samples.sort[5], ObjectSpace.memsize_of(result))
end
