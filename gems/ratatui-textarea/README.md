# ratatui-textarea

A multi line text editor for [ratatui-rb](https://github.com/hwiorn/ratatui-rb).

This is an independent scoped Ruby implementation inspired by ratatui-textarea,
not a binding to the upstream Rust editor or a verified behavior-equivalent port.
Unicode layout and editing semantics differ; do not assume upstream API parity.

The editor owns the text, the cursor and the selection; the application
decides when the text changes and when it is drawn. It draws into anything
that takes a cell: a frame during a draw block, or a buffer built for a test.

## Installation

```sh
gem install ratatui-textarea
```

This gem is pure Ruby, so installing it needs no Rust toolchain. It needs
ratatui-rb 0.6.0 or newer for the frame seam it draws with.

## Usage

```ruby
require "ratatui"
require "ratatui/textarea"

editor = Ratatui::TextArea.new(["hello"])
terminal = Ratatui::Terminal.new
begin
  loop do
    terminal.draw do |frame|
      editor.render(frame, frame.area)
      x, y = editor.cursor_position(frame.area)
      frame.set_cursor_position(x, y)
    end
    event = Ratatui::Events.read
    break if event[:type] == :key && event[:key] == "q"
    editor.handle_key(event)
  end
ensure
  terminal.close
end
```

## Editing

| Method | What it does |
|--------|--------------|
| `insert_str(text)` | Inserts text at the cursor, a newline starts a new line |
| `insert_char(character)` | Inserts one character |
| `insert_newline` | Starts a new line at the cursor |
| `delete_char` | Deletes the character before the cursor |
| `delete_next_char` | Deletes the character at the cursor |
| `delete_line_by_head` | Deletes from the head of the line to the cursor |
| `delete_line_by_end` | Deletes from the cursor to the end of the line |
| `delete_word` | Deletes the word before the cursor |
| `delete_next_word` | Deletes the word at the cursor |
| `clear` | Removes the whole text |

## Moving the cursor

`move_cursor` takes `:forward`, `:back`, `:up`, `:down`, `:head`, `:end`,
`:doc_start`, `:doc_end`, `:word_forward` and `:word_back`.

## Selecting

`select_all` selects everything, `start_selection` starts a selection at the
cursor, `cancel_selection` drops it, and `selected_text` reads it back.

## History

`undo` and `redo` walk the edits. Both return false when there is nothing to
undo or to redo.

## Drawing

`word_wrap` breaks a long line at a word boundary, `line_numbers` draws the
line numbers in a gutter, `cursor_line_style` styles the line the cursor is
on, and `selection_style` styles the selected text.

## Keys

`handle_key` takes a ratatui-rb key event or paste event. It answers the
arrow keys, `:enter`, `:backspace`, `:delete` and `:tab`, the emacs keys
(Ctrl-a, C-f, C-b, C-n, C-p, C-e, C-d, C-k, C-u, C-z, C-y) and the Alt keys
(M-f, M-b, M-<, M->). It returns true when the event changed the editor.

## License

[MIT](LICENSE) © 2026 Tim Lee.

## Editing boundaries (unreleased follow-up)
Cursor columns remain Ruby codepoint offsets but navigation/deletion snap to
extended grapheme boundaries. Painting and wrapping count terminal display cells.
Content edits cancel an existing selection except newline joins, which translate
and snap endpoints forward to the joined cluster boundary. Undo owns copies of
text snapshots. Direct `lines` mutation is observed by layout caching but is not
an edit transaction or an undo entry; callers must not leave cursor rows invalid.
`cursor_position` raises ArgumentError for an empty area; skip cursor placement
when the viewport has no cells. Full upstream behavioral parity is not claimed.
