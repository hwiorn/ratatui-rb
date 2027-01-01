# frozen_string_literal: true
# Run on the same Ruby as the comparison application. This baseline isolates
# layout+cursor from cell drawing; it is not an application FPS claim.
require "json"
require "ratatui/textarea"

def measure(iterations)
  5.times { yield }
  samples = 5.times.map do
    GC.start
    before = GC.stat(:total_allocated_objects)
    start = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    iterations.times { yield }
    elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - start
    { us_per_call: elapsed * 1_000_000 / iterations,
      allocations_per_call: (GC.stat(:total_allocated_objects) - before).fdiv(iterations) }
  end
  { samples: samples, median_us: samples.map { |s| s[:us_per_call] }.sort[2],
    median_allocations: samples.map { |s| s[:allocations_per_call] }.sort[2] }
end

area = Ratatui::Rect.new(0, 0, 80, 12)
results = { ruby: RUBY_DESCRIPTION, scenarios: {} }
[1, 100, 1000].each do |count|
  editor = Ratatui::TextArea.new(Array.new(count) { |i| "line #{i}: " + "abcdef " * 15 })
  results[:scenarios]["unchanged_layout_#{count}_lines"] = measure(count == 1000 ? 20 : 100) do
    editor.send(:visual_rows, area)
    editor.cursor_position(area)
  end
end
puts JSON.pretty_generate(results)
