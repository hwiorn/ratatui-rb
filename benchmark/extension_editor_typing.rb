# frozen_string_literal: true

# One key press at the end of a document: type, delete, lay out, place the
# cursor. tlruby's editor is measured next to it when it can be loaded.
require "json"
require "ratatui/textarea"
begin
  require "tlruby"
  require "tlruby/tui/editor"
rescue LoadError
  nil
end

def measure(count)
  yield
  samples = Array.new(3) do
    GC.start
    allocated = GC.stat(:total_allocated_objects)
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    count.times { yield }
    [(Process.clock_gettime(Process::CLOCK_MONOTONIC) - started) * 1_000_000 / count,
     (GC.stat(:total_allocated_objects) - allocated).fdiv(count)]
  end
  { us: samples.map(&:first).sort[1].round(1), alloc: samples.map(&:last).sort[1].round(1) }
end

area = Ratatui::Rect.new(0, 0, 80, 12)
texts = { ascii: "abcdef " * 8, cjk: "한글 界 abc " * 5, long: "abcdef " * 60 }
report = lambda do |name, result|
  puts format("%-28s %10.1f us %10.1f alloc", name, result[:us], result[:alloc])
end
texts.each do |name, line|
  [1, 100, 1000].each do |size|
    lines = Array.new(size) { |i| "#{i}: #{line}".rstrip }
    times = { 1 => 100, 100 => 10, 1000 => 2 }.fetch(size)
    [false, true].each do |wrap|
      text = Ratatui::TextArea.new(lines, word_wrap: wrap)
      text.move_cursor(:doc_end)
      text.move_cursor(:end)
      result = measure(times) do
        text.insert_str("x")
        text.cursor_position(area)
        text.delete_char
        text.cursor_position(area)
      end
      report.call("#{name} #{size} textarea#{" word" if wrap}", result)
    end
    next unless defined?(TLRuby::TUI::Editor)

    editor = TLRuby::TUI::Editor.new(lines.join("\n"))
    editor.resize(81, 40)
    result = measure(times) do
      editor.type("x")
      editor.window(12)
      editor.perform("tui.editor.deleteCharBackward")
      editor.window(12)
    end
    report.call("#{name} #{size} tlruby", result)
  end
end
