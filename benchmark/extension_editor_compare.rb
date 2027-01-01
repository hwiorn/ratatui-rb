# frozen_string_literal: true
# Same Ruby/core, identical ASCII first-page output and cursor. Measures layout
# only; no claim about editing parity, CJK semantics, terminal I/O or app FPS.
require "json"
require "ratatui/textarea"
require "tlruby"
require "tlruby/tui/editor"

def sample(n)
  5.times { yield }
  values = 5.times.map do
    GC.start
    before = GC.stat(:total_allocated_objects)
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    n.times { yield }
    { us: (Process.clock_gettime(Process::CLOCK_MONOTONIC) - started) * 1_000_000 / n,
      allocations: (GC.stat(:total_allocated_objects) - before).fdiv(n) }
  end
  { samples: values, median_us: values.map { |v| v[:us] }.sort[2], median_allocations: values.map { |v| v[:allocations] }.sort[2] }
end

width = 80
height = 12
area = Ratatui::Rect.new(0, 0, width, height)
revision = IO.popen(["git", "rev-parse", "HEAD"], &:read).strip
results = { ruby: RUBY_DESCRIPTION, core: Ratatui::VERSION, textarea_revision: revision,
  tlruby_revision: ENV.fetch("TLRUBY_BENCH_REVISION", "unknown"),
  workloads: { unchanged: "warm ASCII first-page layout and cursor", edited: "type x, backspace, layout and cursor; history policies differ" }, scenarios: {} }
[1, 100, 1000].each do |count|
  lines = Array.new(count) { |i| "line #{i}: " + "abcdef " * 5 }
  textarea = Ratatui::TextArea.new(lines)
  tlruby = TLRuby::TUI::Editor.new(lines.join("\n"))
  tlruby.resize(width + 1, 40)
  # Constructor inserts at the end; navigate through the public editor API.
  (count * 3 + 2).times { tlruby.perform("tui.editor.cursorUp") }
  tlruby.perform("tui.editor.cursorLineStart")
  expected_rows = textarea.send(:viewport_rows, area).first(height).map { |row| row[:text] }
  actual_rows, actual_cursor = tlruby.window(height)
  raise "outputs differ for #{count} lines" unless actual_rows == expected_rows && actual_cursor == textarea.cursor_position(area)
  n = count == 1000 ? 100 : 500
  # Cold layout starts after construction and cursor alignment. Clear only
  # derived caches, preserving identical editor state and all text.
  cold_textarea = lambda do
    textarea.instance_variable_set(:@viewport_rows, nil)
    textarea.instance_variable_set(:@viewport_lines, nil)
    textarea.send(:viewport_rows, area).first(height)
    textarea.cursor_position(area)
  end
  cold_tlruby = lambda do
    tlruby.instance_variable_set(:@wrap_cache, {})
    tlruby.instance_variable_set(:@last_window_key, nil)
    tlruby.window(height)
  end
  results[:scenarios][count] = {
    equal_output: true,
    textarea_cold_layout: sample(20, &cold_textarea),
    tlruby_cold_layout: sample(20, &cold_tlruby),
    textarea: sample(n) { textarea.send(:viewport_rows, area).first(height); textarea.cursor_position(area) },
    tlruby: sample(n) { tlruby.window(height) },
    textarea_edited: sample(50) do
      textarea.insert_str("x")
      textarea.delete_char
      textarea.send(:viewport_rows, area).first(height)
      textarea.cursor_position(area)
    end,
    tlruby_edited: sample(50) do
      tlruby.type("x")
      tlruby.perform("tui.editor.deleteCharBackward")
      tlruby.window(height)
    end
  }
  rows_after, cursor_after = tlruby.window(height)
  raise "edited outputs differ" unless textarea.text == tlruby.text &&
    textarea.send(:viewport_rows, area).first(height).map { |row| row[:text] } == rows_after &&
    textarea.cursor_position(area) == cursor_after
end
puts JSON.pretty_generate(results)
