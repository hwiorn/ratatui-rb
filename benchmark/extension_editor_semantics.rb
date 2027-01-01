# frozen_string_literal: true
# Differential observations, not an upstream-parity certification.
require "json"
require "ratatui/textarea"
require "tlruby"
require "tlruby/tui/editor"
fixtures = {
  short_ascii: ["hello world"],
  long_ascii: ["line: " + "abcdef " * 15],
  cjk: ["한글과 English 그리고 界" * 4],
  combining: ["e\u0301" * 20],
  emoji: ["👩‍💻" * 10]
}
area = Ratatui::Rect.new(0, 0, 20, 6)
results = fixtures.map do |name, lines|
  left = Ratatui::TextArea.new(lines)
  right = TLRuby::TUI::Editor.new(lines.join("\n"))
  right.resize(21, 20)
  100.times { right.perform("tui.editor.cursorUp") }
  right.perform("tui.editor.cursorLineStart")
  terminal = Ratatui::Terminal.test(20, 6)
  terminal.draw { |frame| left.render(frame, frame.area) }
  rows, cursor = right.window(6)
  native_rows = left.send(:visual_rows, area).first(6).map { |row| row[:text] }
  observation = { fixture: name, same_layout: native_rows == rows,
    textarea_rows: native_rows, tlruby_rows: rows,
    same_cursor: left.cursor_position(area) == cursor,
    textarea_cursor: left.cursor_position(area), tlruby_cursor: cursor }
  left.move_cursor(:forward)
  right.perform("tui.editor.cursorRight")
  observation[:after_right] = { textarea: left.cursor, tlruby: right.cursor }
  left.delete_next_char
  right.perform("tui.editor.deleteCharForward")
  observation[:after_delete_equal] = left.text == right.text
  observation[:textarea_after_delete] = left.text
  observation[:tlruby_after_delete] = right.text
  terminal.close
  observation
end
puts JSON.pretty_generate(ruby: RUBY_DESCRIPTION, observations: results)
