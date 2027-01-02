# frozen_string_literal: true

require "ratatui"
require "ratatui/textarea/version"

module Ratatui
  # A text area is a multi line text editor.
  #
  # The model owns the text, the cursor and the selection; the application
  # decides when the text changes and when it is drawn. The editor draws into
  # anything that takes a cell, so it draws into a frame during a draw block
  # and into a buffer in a test with the same code.
  #
  #   editor = Ratatui::TextArea.new(["hello"])
  #   terminal.draw { |frame| editor.render(frame, frame.area) }
  class TextArea
    def initialize(lines = [], word_wrap: false, line_numbers: false)
      @lines = Array(lines).map { |line| line.to_s.dup.freeze }
      @lines_escaped = false
      @owned_revision = 0
      @lines = [""] if @lines.empty?
      @row = 0
      @col = 0
      @anchor = nil
      @history = []
      @redo = []
      @word_wrap = word_wrap
      @line_numbers = line_numbers
      @cursor_line_style = nil
      @selection_style = nil
      @style = nil
      @scroll = 0
    end

    # The lines of the text.
    def lines
      unless @lines_escaped
        # A change from outside is in no undo step, so steps that build on the
        # current lines no longer hold.
        @history = whole_states(@history)
        @redo = whole_states(@redo)
        @lines = @lines.map(&:dup)
        @lines_escaped = true
      end
      @lines
    end

    # The cursor position as a row and a column.
    def cursor
      [@row, @col]
    end

    # The style of the drawn text.
    attr_accessor :style

    # The style of the line the cursor is on.
    attr_accessor :cursor_line_style

    # The style of the selected text.
    attr_accessor :selection_style

    # Whether a long line wraps at a word boundary.
    def word_wrap
      @word_wrap
    end

    def word_wrap=(value)
      @word_wrap = value ? true : false
    end

    # Whether the line numbers are drawn in a gutter.
    # The first row that is drawn. It follows the cursor.
    def scroll
      @scroll
    end

    def line_numbers
      @line_numbers
    end

    def line_numbers=(value)
      @line_numbers = value ? true : false
    end

    # The whole text, lines joined by a newline.
    def text
      @lines.join("\n")
    end

    # Inserts text at the cursor. A newline starts a new line.
    #
    # The whole text is one edit, so one undo takes the whole text back.
    def insert_str(string)
      return self if string.nil? || string.empty?

      edit do
        line = @lines[@row]
        head = line[0...@col].to_s
        tail = line[@col..].to_s
        pieces = string.split("\n", -1)
        if pieces.length == 1
          @lines[@row] = head + pieces.first + tail
          @col += pieces.first.length
        else
          replacement = [head + pieces.first] + pieces[1...-1] + [pieces.last + tail]
          @lines[@row, 1] = replacement
          @row += pieces.length - 1
          @col = pieces.last.length
        end
      end
      self
    end

    # Inserts one character at the cursor.
    def insert_char(character)
      edit { insert_char!(character) }
      self
    end

    # Starts a new line at the cursor.
    def insert_newline
      edit { insert_newline! }
      self
    end

    # Deletes the character before the cursor, joining the previous line when
    # the cursor is at the head of a line.
    def delete_char
      return self if @col.zero? && @row.zero?

      edit(preserve_selection: @col.zero?) do
        if @col.positive?
          line = @lines[@row]
          previous = single_characters?(line) ? @col - 1 : (grapheme_boundaries(line).reverse.find { |position| position < @col } || 0)
          @lines[@row] = line[0...previous].to_s + line[@col..].to_s
          @col = previous
        elsif @row.positive?
          previous = @lines[@row - 1]
          @col = previous.chars.length
          @lines[@row - 1] = previous + @lines[@row]
          @lines.delete_at(@row)
          move_anchor_for_removed_row(@row, @col)
          @row -= 1
          normalize_join_cursor
        end
      end
      self
    end

    # Deletes the character at the cursor, joining the next line when the
    # cursor is at the end of a line.
    def delete_next_char
      return self if @col >= @lines[@row].chars.length && @row >= @lines.length - 1

      edit(preserve_selection: @col >= @lines[@row].length) do
        line = @lines[@row]
        if @col < line.chars.length
          characters = line.chars
          following = grapheme_boundaries(line).find { |position| position > @col } || characters.length
          characters.slice!(@col...following)
          @lines[@row] = characters.join
        elsif @row < @lines.length - 1
          @lines[@row] = line + @lines[@row + 1]
          @lines.delete_at(@row + 1)
          move_anchor_for_removed_row(@row + 1, line.chars.length)
          normalize_join_cursor
        end
      end
      self
    end

    # Deletes the text from the head of the line to the cursor.
    def delete_line_by_head
      edit do
        characters = @lines[@row].chars
        @lines[@row] = characters[@col..].to_a.join
        @col = 0
      end
      self
    end

    # Deletes the text from the cursor to the end of the line.
    def delete_line_by_end
      edit do
        characters = @lines[@row].chars
        @lines[@row] = characters[0...@col].join
      end
      self
    end

    # Deletes the word before the cursor.
    def delete_word
      start = word_start_backward(@lines[@row], @col)
      start = grapheme_boundaries(@lines[@row]).reverse.find { |position| position <= start } if start
      return self if start.nil? || start == @col

      edit do
        characters = @lines[@row].chars
        @lines[@row] = (characters[0...start] + characters[@col..].to_a).join
        @col = start
      end
      self
    end

    # Deletes the word at the cursor.
    def delete_next_word
      finish = word_end_forward(@lines[@row], @col)
      return self if finish.nil?
      finish = (grapheme_boundaries(@lines[@row]).find { |position| position >= finish + 1 } || @lines[@row].length) - 1

      edit do
        characters = @lines[@row].chars
        @lines[@row] = (characters[0...@col] + characters[(finish + 1)..].to_a).join
      end
      self
    end

    # Removes the whole text.
    def clear
      edit do
        @lines.replace([+""])
        @row = 0
        @col = 0
        @anchor = nil
      end
      self
    end

    # Moves the cursor. The moves are :forward, :back, :up, :down, :head,
    # :end, :doc_start, :doc_end, :word_forward and :word_back.
    def move_cursor(move)
      before = [@row, @col]
      moved = move_cursor_to(move)
      moved && before != [@row, @col]
    end

    # Moves the cursor and answers true.
    def move_cursor_to(move)
      case move
      when :forward
        if @col < @lines[@row].length
          @col = grapheme_boundaries(@lines[@row]).find { |position| position > @col } || @lines[@row].length
        elsif @row < @lines.length - 1
          @row += 1
          @col = 0
        end
      when :back
        if @col.positive?
          @col = grapheme_boundaries(@lines[@row]).reverse.find { |position| position < @col } || 0
        elsif @row.positive?
          @row -= 1
          @col = @lines[@row].chars.length
        end
      when :up
        if @row.positive?
          @row -= 1
          @col = [@col, @lines[@row].chars.length].min
        end
      when :down
        if @row < @lines.length - 1
          @row += 1
          @col = [@col, @lines[@row].chars.length].min
        end
      when :head
        @col = 0
      when :end
        @col = @lines[@row].chars.length
      when :doc_start
        @row = 0
        @col = 0
      when :doc_end
        @row = @lines.length - 1
        @col = @lines[@row].chars.length
      when :word_forward
        start = word_start_forward(@lines[@row], @col)
        @col = start unless start.nil?
      when :word_back
        start = word_start_backward(@lines[@row], @col)
        @col = start unless start.nil?
      end
      @col = grapheme_boundaries(@lines[@row]).reverse.find { |position| position <= @col } || 0
      self
    end

    # Undoes the last edit. Returns false when there is nothing to undo.
    def undo
      return false if @history.empty?

      @redo << take_step(@history.pop)
      true
    end

    # Redoes the last undone edit. Returns false when there is nothing to redo.
    def redo_edit
      return false if @redo.empty?

      @history << take_step(@redo.pop)
      true
    end

    # `redo` is a Ruby keyword, so the method carries another name and
    # answers to both.
    alias_method :redo, :redo_edit

    # Selects the whole text.
    def select_all
      @anchor = [0, 0]
      @row = @lines.length - 1
      @col = @lines[@row].chars.length
      self
    end

    # Starts a selection at the cursor.
    def start_selection
      @anchor = [@row, @col]
      self
    end

    # Drops the selection.
    def cancel_selection
      @anchor = nil
      self
    end

    # The anchor of the selection follows the rows when a line is merged into
    # the one above it.
    def move_anchor_for_removed_row(removed_row, join_column)
      return if @anchor.nil?

      if @anchor[0] == removed_row
        @anchor = [removed_row - 1, join_column + @anchor[1]]
      elsif @anchor[0] > removed_row
        @anchor = [@anchor[0] - 1, @anchor[1]]
      end
      return if @anchor[0].negative?

      @anchor = [@anchor[0], [@anchor[1], @lines[@anchor[0]].chars.length].min]
    end

    # Whether a selection is held.
    def selecting?
      !@anchor.nil?
    end

    # The selected text.
    def selected_text
      range = selection
      return "" if range.nil?

      first, last = range
      (first[0]..last[0]).map do |row|
        characters = @lines[row].chars
        from = row == first[0] ? first[1] : 0
        to = row == last[0] ? last[1] : characters.length
        characters[from...to].to_a.join
      end.join("\n")
    end

    # The selected range as a first and a last position.
    def selection
      return nil if @anchor.nil?

      [@anchor, [@row, @col]].sort_by { |(row, column)| [row, column] }
    end

    # Draws the text into a target at an area.
    #
    # The target takes a cell at an absolute position, so both a frame and a
    # buffer work.
    def render(target, area)
      rows = viewport_rows(area)
      scroll_to_cursor(rows, area.height)
      visible = [area.height, rows.length - @scroll].min
      visible.times do |offset|
        draw_row(target, area, rows[@scroll + offset], area.y + offset)
      end
      self
    end

    # Where the cursor goes on the screen, as an x and a y.
    def cursor_position(area)
      raise ArgumentError, "cursor needs a nonempty area" if area.empty?

      rows = viewport_rows(area)
      scroll_to_cursor(rows, area.height)
      index = cursor_row_index(rows)
      row = rows[index] || { start: 0 }
      prefix = @lines[@row][row[:start]...@col].to_s
      x = area.x + gutter_width(area) + Ratatui::Span.raw(prefix).width
      # The cursor stays inside the area, also when the line is as wide as
      # the area.
      x = area.x + area.width - 1 if x >= area.x + area.width
      y = area.y + index - @scroll
      [x, y]
    end

    # Applies a key event or a paste event. Returns true when the event
    # changed the text or the cursor.
    def handle_key(event)
      before = snapshot
      case event[:type]
      when :paste
        insert_str(event[:text].to_s)
        true
      when :key
        handle_key_event(event)
      end
      snapshot != before
    end

    private

    def handle_key_event(event)
      return false if event[:kind] == :release

      key = event[:key]
      modifiers = event[:modifiers] || []
      control = modifiers.include?(:ctrl)
      alt = modifiers.include?(:alt)

      case key
      when :left then move_cursor(:back)
      when :right then move_cursor(:forward)
      when :up then move_cursor(:up)
      when :down then move_cursor(:down)
      when :home then move_cursor(:head)
      when :end then move_cursor(:end)
      when :page_up then move_cursor(:up)
      when :page_down then move_cursor(:down)
      when :enter then insert_newline
      when :backspace then delete_char
      when :delete then delete_next_char
      when :tab then insert_str("\t")
      else
        return handle_control_key(key, control, alt) if control || alt
        return false unless key.is_a?(String) && key.length == 1

        insert_str(key)
      end
      true
    end

    def handle_control_key(key, control, alt)
      if control
        case key
        when "a" then select_all
        when "f" then move_cursor(:forward)
        when "b" then move_cursor(:back)
        when "n" then move_cursor(:down)
        when "p" then move_cursor(:up)
        when "e" then move_cursor(:end)
        when "d" then delete_next_char
        when "k" then delete_line_by_end
        when "u" then delete_line_by_head
        when "z" then undo
        when "y" then redo_edit
        else return false
        end
        return true
      end

      case key
      when "f" then move_cursor(:word_forward)
      when "b" then move_cursor(:word_back)
      when "<" then move_cursor(:doc_start)
      when ">" then move_cursor(:doc_end)
      else return false
      end
      true
    end

    # Runs one edit and records it as one undo step. The block may replace,
    # add or remove lines only from the upper to the lower of the cursor rows
    # before and after it: step_back_to records no other line.
    def edit(preserve_selection: false)
      before = snapshot
      @lines = @lines.dup unless @lines_escaped
      yield
      unless @lines_escaped
        # The other strings are already owned and frozen.
        first = [before[:row], @row].min
        last = [[before[:row], @row].max, @lines.length - 1].min
        first.upto(last) { |index| @lines[index].freeze }
      end
      content_changed = @lines != before[:lines]
      return unless content_changed || @row != before[:row] || @col != before[:col] || @anchor != before[:anchor]

      if content_changed
        @anchor = nil unless preserve_selection
        normalize_join_cursor unless single_characters?(@lines[@row])
      end
      @owned_revision += 1 if content_changed && !@lines_escaped
      @history << (@lines_escaped ? before : step_back_to(before))
      @redo.clear
    end

    # Inserts one character without a history entry of its own.
    def insert_char!(character)
      characters = @lines[@row].chars
      characters.insert(@col, character)
      @lines[@row] = characters.join
      @col += character.length
      unless single_characters?(@lines[@row])
        @col = grapheme_boundaries(@lines[@row]).find { |position| position >= @col } || @lines[@row].length
      end
    end

    # Starts a new line without a history entry of its own.
    def insert_newline!
      characters = @lines[@row].chars
      head = characters[0...@col].join
      tail = characters[@col..].to_a.join
      @lines[@row] = head
      @lines.insert(@row + 1, tail)
      @row += 1
      @col = 0
    end

    # Characters two cells wide that never join the one before or after them:
    # Hangul syllables, the main block of ideographs, Hiragana and Katakana.
    WIDE = "\u{AC00}-\u{D7A3}\u{4E00}-\u{9FFF}\u{3041}-\u{3096}\u{30A1}-\u{30FA}"
    private_constant :WIDE

    # Whether every character of a line is known to be a grapheme of its own.
    def single_characters?(text)
      return !text.include?("\r\n") if text.ascii_only?

      text.encoding == Encoding::UTF_8 && text.match?(/\A[ -~#{WIDE}]*\z/o)
    end

    def grapheme_boundaries(text)
      return (0..text.length).to_a if single_characters?(text)

      position = 0
      [0] + text.scan(/\X/).map { |cluster| position += cluster.length }
    end

    def normalize_join_cursor
      boundaries = grapheme_boundaries(@lines[@row])
      @col = boundaries.find { |position| position >= @col } || @lines[@row].length
      if @anchor && @anchor[0] == @row
        @anchor = [@row, boundaries.find { |position| position >= @anchor[1] } || @lines[@row].length]
      end
    end

    def snapshot
      # Own immutable text for history, but reuse unchanged line snapshots.
      # Public mutable lines are compared by content, never retained as keys.
      return { lines: @lines, row: @row, col: @col, anchor: @anchor&.dup } unless @lines_escaped

      unless @snapshot_lines == @lines
        previous = @snapshot_lines || []
        @snapshot_lines = @lines.each_with_index.map do |line, index|
          previous[index] == line ? previous[index] : line.dup.freeze
        end.freeze
      end
      { lines: @snapshot_lines, row: @row, col: @col, anchor: @anchor&.dup }
    end

    # The step that turns the current lines into the ones before an edit. An
    # edit replaces lines only between the old and the new cursor row, so the
    # step has the former lines of that span and not the whole document.
    def step_back_to(before)
      first, last = [before[:row], @row].minmax
      added = [last, @lines.length - 1].min - first + 1
      removed = added + before[:lines].length - @lines.length
      { first: first, added: added, removed: before[:lines][first, removed],
        row: before[:row], col: before[:col], anchor: before[:anchor] }
    end

    # Applies an undo or redo step and returns the step that reverts it.
    def take_step(step)
      back = { row: @row, col: @col, anchor: @anchor }
      if @lines_escaped
        back[:lines] = snapshot[:lines]
        @lines.replace(step[:lines].map(&:dup))
      else
        back.update(first: step[:first], added: step[:removed].length, removed: @lines[step[:first], step[:added]])
        @lines = with_step(@lines, step)
        @owned_revision += 1
      end
      @row = step[:row]
      @col = step[:col]
      @anchor = step[:anchor]
      back
    end

    def with_step(lines, step)
      lines = lines.dup
      lines[step[:first], step[:added]] = step[:removed]
      lines
    end

    # The steps with the whole document each leads to, last step first.
    def whole_states(steps)
      lines = @lines
      steps.reverse.map do |step|
        lines = with_step(lines, step)
        { lines: lines, row: step[:row], col: step[:col], anchor: step[:anchor] }
      end.reverse
    end

    def text_width(area)
      [area.width - gutter_width(area), 0].max
    end

    def gutter_width(area)
      return 0 unless @line_numbers

      @lines.length.to_s.length + 1
    end

    # A prefix through the cursor plus a viewport's worth of logical rows is
    # sufficient for painting/cursor queries. Never inspect an invisible tail.
    # Prefix offsets preserve the public visual-row scroll coordinate system.
    def viewport_rows(area)
      width = text_width(area)
      count = [@row + area.height + 1, @lines.length].min
      lines = @lines.first(count)
      unchanged = @viewport_revision == @owned_revision && !@lines_escaped
      unchanged ||= @viewport_lines == lines
      if @viewport_rows && @viewport_width == width && @viewport_wrap == @word_wrap && @viewport_count == count && unchanged
        return @viewport_rows
      end

      reusable = @viewport_rows && @viewport_width == width && @viewport_wrap == @word_wrap
      previous = (@viewport_lines if reusable) || []
      kept = shared_prefix(previous, lines)
      layout_from(kept, previous, lines, width)
      @viewport_width = width
      @viewport_wrap = @word_wrap
      @viewport_lines = (previous.first(kept) + lines.drop(kept).map { |line| line.frozen? ? line : line.dup.freeze }).freeze
      @viewport_revision = @owned_revision
      @viewport_count = count
      @viewport_rows
    end

    # Wraps the lines after the kept ones, except those that did not change.
    # @viewport_starts has the first drawn row of every line and then the end.
    def layout_from(kept, previous, lines, width)
      old_rows = @viewport_rows
      old_starts = @viewport_starts
      rows = kept.zero? ? [] : old_rows.first(old_starts[kept])
      starts = kept.zero? ? [0] : old_starts.first(kept + 1)
      kept.upto(lines.length - 1) do |index|
        line = lines[index]
        if previous[index] == line
          rows.concat(old_rows[old_starts[index]...old_starts[index + 1]])
        else
          wrap_line(line, width).each_with_index do |piece, piece_index|
            rows << { text: piece[:text], row: index, start: piece[:start], end: piece[:end], first: piece_index.zero? }
          end
        end
        starts << rows.length
      end
      @viewport_rows = rows
      @viewport_starts = starts
    end

    # How many lines at the head of both arrays are equal. It halves the rest
    # and compares whole arrays, which takes identical strings as equal.
    def shared_prefix(previous, lines)
      low = 0
      high = [previous.length, lines.length].min
      return high if previous.first(high) == lines.first(high)

      while low < high
        middle = (low + high + 1) / 2
        if previous[low...middle] == lines[low...middle]
          low = middle
        else
          high = middle - 1
        end
      end
      low
    end

    def visual_rows(area)
      width = text_width(area)
      # lines is a public mutable array: compare against owned immutable text
      # snapshots so replace/append/reorder cannot leave a stale cached layout.
      if @layout_width == width && @layout_wrap == @word_wrap && @layout_lines == @lines
        return @layout_rows
      end

      rows = []
      @lines.each_with_index do |line, index|
        wrap_line(line, width).each_with_index do |piece, piece_index|
          rows << { text: piece[:text], row: index, start: piece[:start], end: piece[:end], first: piece_index.zero? }
        end
      end
      @layout_width = width
      @layout_wrap = @word_wrap
      @layout_lines = @lines.map { |line| line.dup.freeze }.freeze
      @layout_rows = rows
    end

    # Splits a line into the pieces that are drawn one under the other.
    def wrap_line(line, width)
      return [{ text: "", start: 0, end: 0 }] if width.zero?

      pieces = if @word_wrap
        wrap_by_word(line, width)
      else
        wrap_display_cells(line, width, 0)
      end
      pieces.empty? ? [{ text: "", start: 0, end: 0 }] : pieces
    end

    def wrap_display_cells(line, width, start)
      if printable_ascii?(line)
        return (0...line.length).step(width).map do |offset|
          text = line[offset, width]
          { text: text, start: start + offset, end: start + offset + text.length }
        end
      end

      if !line.ascii_only? && plain?(line) && plain_width(line) <= width
        return [{ text: line.dup, start: start, end: start + line.length }]
      end

      pieces = []
      used = 0
      text = +""
      line.scan(/\X/).each do |cluster|
        cells = cluster_width(cluster)
        if used + cells > width && !text.empty?
          pieces << { text: text, start: start, end: start + text.length }
          start += text.length
          text = +""
          used = 0
        end
        text << cluster
        used += cells
      end
      pieces << { text: text, start: start, end: start + text.length } unless text.empty?
      pieces
    end

    # Whether a line has only graphemes of one character whose width is known.
    def plain?(text)
      text.ascii_only? ? printable_ascii?(text) : single_characters?(text)
    end

    # A character of a plain line has one byte and one cell, or three and two.
    def plain_width(text)
      (text.length + text.bytesize) / 2
    end

    # Whether every character is one cell wide and a grapheme of its own.
    def printable_ascii?(text)
      text.match?(/\A[ -~]*\z/)
    end

    # The cells of a grapheme. Common single characters are answered here,
    # since a native call for each one costs more than the rest of wrapping.
    def cluster_width(cluster)
      if cluster.length == 1 && cluster.encoding == Encoding::UTF_8
        return 1 if cluster.match?(/\A[ -~]\z/)
        return 2 if cluster.match?(/\A[#{WIDE}]\z/o)
      end
      Ratatui::Span.raw(cluster).width
    end

    # Greedy word wrapping in display cells, retaining whitespace and original
    # codepoint offsets. Oversized tokens use the same grapheme-safe splitter.
    def wrap_by_word(line, width)
      plain = plain?(line)
      return [{ text: line.dup, start: 0, end: line.length }] if plain && plain_width(line).between?(1, width)

      pieces = []
      text = +""
      start = 0
      used = 0
      tokens = plain ? line.scan(/\A +|[^ ]+ */) : word_tokens(line)
      tokens.each do |token|
        cells = plain?(token) ? plain_width(token) : Ratatui::Span.raw(token).width
        if !text.empty? && used + cells > width
          pieces << { text: text, start: start, end: start + text.length }
          start += text.length
          text = +""
          used = 0
        end
        if cells > width
          chunks = wrap_display_cells(token, width, start)
          pieces.concat(chunks)
          start += token.length
        else
          text << token
          used += cells
        end
      end
      pieces << { text: text, start: start, end: start + text.length } unless text.empty?
      pieces
    end

    # Words with the whitespace that follows them, cut between graphemes.
    def word_tokens(line)
      tokens = []
      after_space = false
      line.scan(/\X/) do |cluster|
        space = cluster.match?(/\A\s/)
        if tokens.empty? || (!space && after_space)
          tokens << +cluster
        else
          tokens.last << cluster
        end
        after_space = space
      end
      tokens
    end

    def cursor_row_index(rows)
      drawn = (@viewport_starts[@row]...@viewport_starts[@row + 1])
      drawn.find { |index| @col >= rows[index][:start] && @col < rows[index][:end] } ||
        drawn.find { |index| @col == rows[index][:end] } || drawn.first
    end

    def scroll_to_cursor(rows, height)
      index = cursor_row_index(rows)
      @scroll = index if index < @scroll
      @scroll = index - height + 1 if height.positive? && index >= @scroll + height
      @scroll = 0 if @scroll.negative?
      @scroll
    end

    def draw_row(target, area, row, y)
      x = area.x + gutter_width(area)
      if @line_numbers
        number = row[:first] ? "#{row[:row] + 1} " : "  "
        target.set_string(area.x, y, number[0, area.width], Ratatui::Style.new) if area.width.positive?
      end
      return if text_width(area).zero?

      row_style = row[:row] == @row ? @cursor_line_style : nil
      selection = selection_range_in_row(row)
      if row_style.nil? && selection.nil?
        text = clip_display_cells(row[:text], text_width(area))
        target.set_string(x, y, text, @style || Ratatui::Style.new)
        return
      end

      text = clip_display_cells(row[:text], text_width(area))
      plain = Ratatui::Style.reset
      plain = plain.patch(@style) if @style
      plain = plain.patch(row_style) if row_style
      if @selection_style.nil? || selection.nil?
        target.set_string(x, y, text, plain)
        return
      end

      from = cluster_start(text, selection.from - row[:start])
      to = cluster_start(text, selection.to - row[:start])
      selected = plain.patch(@selection_style)
      [[text[0, from], plain], [text[from...to], selected], [text[to..], plain]].each do |run, style|
        next if run.empty?

        target.set_string(x, y, run, style)
        x += Ratatui::Span.raw(run).width
      end
    end

    # The first grapheme cluster that starts at or after a character offset.
    def cluster_start(text, offset)
      return offset.clamp(0, text.length) if text.ascii_only?

      start = 0
      text.each_grapheme_cluster do |cluster|
        break if start >= offset

        start += cluster.length
      end
      start
    end

    def clip_display_cells(text, width)
      return text if text.ascii_only? && text.bytesize <= width
      return text if !text.ascii_only? && plain?(text) && plain_width(text) <= width

      used = 0
      text.scan(/\X/).take_while do |cluster|
        used += cluster_width(cluster)
        used <= width
      end.join
    end

    # The columns of the selection that fall on a drawn row.
    def selection_range_in_row(row)
      range = selection
      return nil if range.nil?

      first, last = range
      return nil unless row[:row] >= first[0] && row[:row] <= last[0]

      from = row[:row] == first[0] ? first[1] : 0
      to = row[:row] == last[0] ? last[1] : row[:end]
      from = row[:start] if from < row[:start]
      to = row[:end] if to > row[:end]
      return nil if to <= from

      Columns.new(from, to)
    end

    # A range of columns on a drawn row.
    class Columns
      attr_reader :from, :to

      def initialize(from, to)
        @from = from
        @to = to
      end
    end

    # The kind of a character for word boundaries: a space, a punctuation mark
    # or anything else.
    def char_kind(character)
      return :space if character.match?(/\s/)
      return :other if character == "_"
      return :punct if character.ascii_only? && character.match?(/[[:punct:]]/)

      :other
    end

    def word_clusters(line)
      offset = 0
      line.scan(/\X/).map do |cluster|
        entry = [offset, offset + cluster.length, char_kind(cluster[0])]
        offset += cluster.length
        entry
      end
    end

    # Word transitions are classified by the base of whole graphemes.
    def word_start_forward(line, start_col)
      clusters = word_clusters(line)
      index = clusters.index { |from, to, _| start_col >= from && start_col < to }
      return nil unless index

      previous = clusters[index][2]
      clusters.drop(index + 1).each do |from, _, current|
        return from if current != :space && previous != current

        previous = current
      end
      nil
    end

    def word_end_forward(line, start_col)
      clusters = word_clusters(line)
      index = clusters.index { |from, to, _| start_col >= from && start_col < to }
      return nil unless index

      previous = clusters[index][2]
      finish = clusters[index][1]
      clusters.drop(index + 1).each do |_, to, current|
        return finish - 1 if previous != :space && current != previous

        previous = current
        finish = to
      end
      previous == :space ? nil : finish - 1
    end

    def word_start_backward(line, start_col)
      clusters = word_clusters(line).take_while { |from, _, _| from < start_col }
      return nil if clusters.empty?

      current = clusters.last[2]
      first = clusters.last[0]
      clusters[0...-1].reverse_each do |from, to, following|
        return to if current != :space && following != current

        first = from
        current = following
      end
      current == :space ? nil : first
    end
  end
end
