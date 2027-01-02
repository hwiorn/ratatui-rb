# frozen_string_literal: true
# Paint the same already-selected ASCII viewport into real test Frames.
# Uses equal output assertions before timing; excludes terminal I/O.
require "json"
require "ratatui/textarea"
require "tlruby"
require "tlruby/tui/editor"
lines = Array.new(1000) { |i| "line #{i}: " + "abcdef " * 5 }
width = 80
height = 12
textarea = Ratatui::TextArea.new(lines)
editor = TLRuby::TUI::Editor.new(lines.join("\n"))
editor.resize(width + 1, 40)
1002.times { editor.perform("tui.editor.cursorUp") }
editor.perform("tui.editor.cursorLineStart")
a = Ratatui::Terminal.test(width, height)
b = Ratatui::Terminal.test(width, height)
left = lambda { a.draw { |frame| textarea.render(frame, frame.area); frame.set_cursor_position(*textarea.cursor_position(frame.area)) } }
right = lambda do
  b.draw do |frame|
    rows, cursor = editor.window(height)
    rows.each_with_index { |line, row| frame.set_string(0, row, line, Ratatui::Style.new) }
    frame.set_cursor_position(*cursor)
  end
end
counts = Hash.new(0)
recorder = Module.new do
  define_method(:set_string) do |*arguments|
    counts[:set_string] += 1
    super(*arguments)
  end
  define_method(:set_cell) do |*arguments|
    counts[:set_cell] += 1
    super(*arguments)
  end
end
Ratatui::Frame.prepend(recorder)
left.call
left_calls = counts.dup
counts.clear
right.call
right_calls = counts.dup
cells = ->(terminal) { terminal.buffer.content.map { |cell| [cell.symbol, cell.style, cell.diff_option, cell.diff_width] } }
raise "paint differs" unless cells.call(a) == cells.call(b)
measure = lambda do |operation|
  5.times { operation.call }
  samples = 5.times.map do
    GC.start
    before = GC.stat(:total_allocated_objects)
    start = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    100.times { operation.call }
    { us: (Process.clock_gettime(Process::CLOCK_MONOTONIC) - start) * 10000,
      allocations: (GC.stat(:total_allocated_objects) - before) / 100.0 }
  end
  { samples: samples, median_us: samples.map { |x| x[:us] }.sort[2], median_allocations: samples.map { |x| x[:allocations] }.sort[2] }
end
puts JSON.pretty_generate(ruby: RUBY_DESCRIPTION, textarea_revision: IO.popen(["git", "rev-parse", "HEAD"], &:read).strip,
  tlruby_revision: ENV.fetch("TLRUBY_BENCH_REVISION", "unknown"), equal_frame_output: true,
  per_frame_native_calls: { textarea: left_calls, tlruby_adapter: right_calls },
  textarea: measure.call(left), tlruby_adapter: measure.call(right))
a.close;b.close
