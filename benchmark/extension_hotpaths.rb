# frozen_string_literal: true
# Costs of a styled TextArea and a ScrollView that show the same text. Only the
# text is compared here: the cursor line of the TextArea is red on purpose. Cell
# by cell equality with the former code is in spec/extension_hotpath_spec.rb and
# gems/ratatui-textarea/spec/textarea_spec.rb.
require "json"
require "ratatui"
require "ratatui/textarea"
require "ratatui/tui_widgets"

def measure(count)
  5.times { yield }
  5.times.map do
    GC.start
    before = GC.stat(:total_allocated_objects)
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    count.times { yield }
    { us: (Process.clock_gettime(Process::CLOCK_MONOTONIC) - started) * 1_000_000 / count,
      alloc: (GC.stat(:total_allocated_objects) - before).fdiv(count) }
  end
end

area = Ratatui::Rect.new(0, 0, 80, 12)
frame = Ratatui::Terminal.test(80, 12)
text = Ratatui::TextArea.new(Array.new(1000) { |i| "row #{i}: " + "abcdef " * 5 })
text.cursor_line_style = Ratatui::Style.new.fg(:red)
view = Ratatui::Widgets::ScrollView.new(80, 1000)
1000.times { |i| view.buffer.set_string(0, i, "row #{i}: " + "abcdef " * 5, Ratatui::Style.new) }
state = Ratatui::Widgets::ScrollViewState.new
run_text = -> { frame.draw { |f| text.render(f, area) }; frame.lines }
run_view = -> { frame.draw { |f| view.render(f, area, state) }; frame.lines }
text_lines = run_text.call
view_lines = run_view.call
raise "styled and view lines differ" unless text_lines == view_lines
calls = Hash.new(0)
counter = lambda do |*names|
  Module.new do
    names.each do |name|
      define_method(name) do |*args|
        calls[name] += 1
        super(*args)
      end
    end
  end
end
Ratatui::Frame.prepend(counter.call(:set_cell, :set_string))
Ratatui::Buffer.prepend(counter.call(:copy_viewport_to))
results = {}
{ textarea_styled: run_text, scroll_view: run_view }.each do |name, work|
  calls.clear
  work.call
  native_calls = calls.dup
  raise "no native call counted for #{name}" if native_calls.empty?

  samples = measure(50) { work.call }
  results[name] = { native_calls: native_calls, samples: samples,
    median_us: samples.map { |x| x[:us] }.sort[2], median_alloc: samples.map { |x| x[:alloc] }.sort[2] }
end
frame.close
puts JSON.pretty_generate(ruby: RUBY_DESCRIPTION, revision: IO.popen(["git", "rev-parse", "HEAD"], &:read).strip,
  equal_lines: true, area: [80, 12], logical_rows: 1000, results: results)
