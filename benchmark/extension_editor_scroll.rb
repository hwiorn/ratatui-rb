# frozen_string_literal: true
require "json"
require "ratatui/textarea"
require "tlruby"
require "tlruby/tui/editor"
lines = Array.new(1000) { |i| "row #{i} " + "ascii " * 4 }
area = Ratatui::Rect.new(0, 0, 80, 12)
left = Ratatui::TextArea.new(lines)
right = TLRuby::TUI::Editor.new(lines.join("\n"))
right.resize(81, 40)
left.move_cursor(:doc_end)
right.perform("tui.editor.cursorLineEnd")
viewport = lambda do
  rows = left.send(:viewport_rows, area)
  left.cursor_position(area)
  rows.drop(left.scroll).first(area.height).map { |row| row[:text] }
end
rr, rc = right.window(12)
raise "end viewport differs" unless viewport.call == rr && left.cursor_position(area) == rc
measure = lambda do |operation|
  samples = 5.times.map do
    GC.start
    before = GC.stat(:total_allocated_objects)
    start = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    50.times { operation.call }
    { us: (Process.clock_gettime(Process::CLOCK_MONOTONIC) - start) * 20000,
      allocations: (GC.stat(:total_allocated_objects) - before) / 50.0 }
  end
  { samples: samples, median_us: samples.map { |s| s[:us] }.sort[2] }
end
puts JSON.pretty_generate(ruby: RUBY_DESCRIPTION, textarea_revision: IO.popen(["git", "rev-parse", "HEAD"], &:read).strip,
  tlruby_revision: ENV.fetch("TLRUBY_BENCH_REVISION", "unknown"), workload: "warm end-of-document up/down navigation and viewport, equal output checked",
  textarea: measure.call(lambda { left.move_cursor(:up); viewport.call; left.move_cursor(:down); viewport.call }),
  tlruby: measure.call(lambda { right.perform("tui.editor.cursorUp"); right.window(12); right.perform("tui.editor.cursorDown"); right.window(12) }))
