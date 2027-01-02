# frozen_string_literal: true

# A whole frame after one key press at the end of a 1000 line document: edit,
# layout, painting, cursor and the diff of a 100x40 test terminal. The editor
# of tlruby is painted the way its own rows come, one set_string for each.
require "ratatui/textarea"
require "tlruby"
require "tlruby/tui/editor"

def cells(terminal)
  terminal.buffer.content.map { |cell| [cell.symbol, cell.style, cell.diff_option, cell.diff_width] }
end

def measure(name)
  10.times { yield }
  samples = Array.new(5) do
    GC.start
    allocated = GC.stat(:total_allocated_objects)
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    100.times { yield }
    [(Process.clock_gettime(Process::CLOCK_MONOTONIC) - started) * 10_000,
     (GC.stat(:total_allocated_objects) - allocated) / 100.0]
  end
  puts format("%-24s %8.1f us %8.1f alloc", name, samples.map(&:first).sort[2], samples.map(&:last).sort[2])
end

{ "ascii" => "abcdef " * 8, "korean" => "한글 단어 abc " * 5 }.each do |name, words|
  lines = Array.new(1000) { |i| "#{i}: #{words}".rstrip }
  text = Ratatui::TextArea.new(lines)
  text.move_cursor(:doc_end)
  editor = TLRuby::TUI::Editor.new(lines.join("\n"))
  editor.resize(101, 40)
  plain = Ratatui::Style.new
  draw_text = lambda do |terminal|
    terminal.draw do |frame|
      text.render(frame, frame.area)
      frame.set_cursor_position(*text.cursor_position(frame.area))
    end
  end
  draw_editor = lambda do |terminal|
    terminal.draw do |frame|
      rows, cursor = editor.window(40)
      rows.each_with_index { |row, y| frame.set_string(0, y, row, plain) }
      frame.set_cursor_position(*cursor)
    end
  end
  left = Ratatui::Terminal.test(100, 40)
  right = Ratatui::Terminal.test(100, 40)
  draw_text.call(left)
  draw_editor.call(right)
  raise "#{name}: screens differ" unless cells(left) == cells(right)

  measure("#{name} textarea") do
    text.insert_str("x")
    draw_text.call(left)
    text.delete_char
    draw_text.call(left)
  end
  measure("#{name} tlruby") do
    editor.type("x")
    draw_editor.call(right)
    editor.perform("tui.editor.deleteCharBackward")
    draw_editor.call(right)
  end
  raise "#{name}: screens differ after editing" unless cells(left) == cells(right)
end
