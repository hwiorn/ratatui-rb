# frozen_string_literal: true

require "spec_helper"

RSpec.describe Ratatui::TextArea do
  def key(name, modifiers: [], kind: :press)
    { type: :key, key: name, modifiers: modifiers, kind: kind }
  end

  describe "the model" do
    it "starts with one empty line and the cursor at the top left" do
      area = described_class.new
      expect(area.lines).to eq([""])
      expect(area.cursor).to eq([0, 0])
    end

    it "keeps the lines it was built with" do
      expect(described_class.new(%w[one two]).lines).to eq(%w[one two])
    end

    it "inserts text at the cursor" do
      area = described_class.new(["ab"])
      area.insert_str("XY")
      expect(area.lines).to eq(["XYab"])
      expect(area.cursor).to eq([0, 2])
    end

    it "inserts a newline as a new line" do
      area = described_class.new(["ab"])
      area.insert_str("c\nd")
      expect(area.lines).to eq(["c", "dab"])
      expect(area.cursor).to eq([1, 1])
    end

    it "deletes the character before the cursor" do
      area = described_class.new(["abc"])
      area.move_cursor(:end)
      area.delete_char
      expect(area.lines).to eq(["ab"])
      expect(area.cursor).to eq([0, 2])
    end

    it "joins the previous line when the cursor is at the head" do
      area = described_class.new(%w[ab cd])
      area.move_cursor(:down)
      area.delete_char
      expect(area.lines).to eq(["abcd"])
      expect(area.cursor).to eq([0, 2])
    end

    it "deletes the character at the cursor" do
      area = described_class.new(["abc"])
      area.delete_next_char
      expect(area.lines).to eq(["bc"])
    end

    it "deletes to the head of the line" do
      area = described_class.new(["abcdef"])
      area.move_cursor(:forward)
      area.delete_line_by_head
      expect(area.lines).to eq(["bcdef"])
      expect(area.cursor).to eq([0, 0])
    end

    it "deletes to the end of the line" do
      area = described_class.new(["abcdef"])
      area.move_cursor(:forward)
      area.delete_line_by_end
      expect(area.lines).to eq(["a"])
    end

    it "deletes the word before the cursor" do
      area = described_class.new(["hello world"])
      area.move_cursor(:end)
      area.delete_word
      expect(area.lines).to eq(["hello "])
    end

    it "clears the text" do
      area = described_class.new(%w[one two])
      area.clear
      expect(area.lines).to eq([""])
      expect(area.cursor).to eq([0, 0])
    end
  end

  describe "the cursor" do
    it "moves forward and back across the line boundary" do
      area = described_class.new(%w[ab cd])
      area.move_cursor(:end)
      area.move_cursor(:forward)
      expect(area.cursor).to eq([1, 0])
      area.move_cursor(:back)
      expect(area.cursor).to eq([0, 2])
    end

    it "moves to the head and the end of the line" do
      area = described_class.new(["abc"])
      area.move_cursor(:end)
      expect(area.cursor).to eq([0, 3])
      area.move_cursor(:head)
      expect(area.cursor).to eq([0, 0])
    end

    it "moves to the start and the end of the text" do
      area = described_class.new(%w[ab cd])
      area.move_cursor(:doc_end)
      expect(area.cursor).to eq([1, 2])
      area.move_cursor(:doc_start)
      expect(area.cursor).to eq([0, 0])
    end

    it "moves by word" do
      area = described_class.new(["alpha beta"])
      area.move_cursor(:word_forward)
      expect(area.cursor).to eq([0, 6])
      area.move_cursor(:word_back)
      expect(area.cursor).to eq([0, 0])
    end

    it "keeps the column when moving between lines" do
      area = described_class.new(%w[abcd ef])
      area.move_cursor(:forward)
      area.move_cursor(:forward)
      area.move_cursor(:down)
      expect(area.cursor).to eq([1, 2])
    end
  end

  describe "the history" do
    it "undoes and redoes an edit" do
      area = described_class.new(["a"])
      area.insert_str("b")
      expect(area.lines).to eq(["ba"])
      area.undo
      expect(area.lines).to eq(["a"])
      area.redo
      expect(area.lines).to eq(["ba"])
    end

    it "does not undo a move" do
      area = described_class.new(["a"])
      area.move_cursor(:end)
      expect(area.undo).to be(false)
      expect(area.cursor).to eq([0, 1])
    end
  end

  describe "the selection" do
    it "selects all the text" do
      area = described_class.new(%w[ab cd])
      area.select_all
      expect(area.selected_text).to eq("ab\ncd")
    end

    it "keeps the selected text while the cursor moves" do
      area = described_class.new(["abc"])
      area.move_cursor(:forward)
      area.start_selection
      area.move_cursor(:forward)
      expect(area.selected_text).to eq("b")
    end

    it "cancels the selection" do
      area = described_class.new(["abc"])
      area.select_all
      area.cancel_selection
      expect(area.selected_text).to eq("")
    end
  end

  describe "the drawing" do
    let(:area) { Ratatui::Rect.new(0, 0, 10, 3) }

    it "draws the lines into a buffer" do
      buffer = Ratatui::Buffer.empty(area)
      described_class.new(%w[one two]).render(buffer, area)
      expect(buffer.cell(0, 0).symbol).to eq("o")
      expect(buffer.cell(0, 1).symbol).to eq("t")
    end

    it "draws the cursor line with its style" do
      buffer = Ratatui::Buffer.empty(area)
      text = described_class.new(%w[one two])
      text.cursor_line_style = Ratatui::Style.new.bg(:blue)
      text.render(buffer, area)
      expect(buffer.cell(0, 0).style.bg).to eq(Ratatui::Color.named(:blue))
      expect(buffer.cell(0, 1).style.bg).not_to eq(Ratatui::Color.named(:blue))
    end

    it "wraps a long line when word wrap is on" do
      buffer = Ratatui::Buffer.empty(Ratatui::Rect.new(0, 0, 4, 3))
      text = described_class.new(["abcdef gh"])
      text.word_wrap = true
      text.render(buffer, Ratatui::Rect.new(0, 0, 4, 3))
      expect(buffer.cell(0, 0).symbol).to eq("a")
      expect(buffer.cell(0, 1).symbol).to eq("e")
    end

    it "draws the line numbers in a gutter" do
      buffer = Ratatui::Buffer.empty(area)
      text = described_class.new(%w[one two])
      text.line_numbers = true
      text.render(buffer, area)
      expect(buffer.cell(0, 0).symbol).to eq("1")
      expect(buffer.cell(0, 1).symbol).to eq("2")
    end

    it "reports where the cursor goes on the screen" do
      text = described_class.new(%w[one two])
      text.move_cursor(:down)
      expect(text.cursor_position(area)).to eq([0, 1])
    end
  end

  describe "the key handling" do
    it "inserts a typed character" do
      area = described_class.new
      expect(area.handle_key(key("a"))).to be(true)
      expect(area.lines).to eq(["a"])
    end

    it "moves the cursor on an arrow key" do
      area = described_class.new(%w[ab cd])
      area.handle_key(key(:down))
      expect(area.cursor).to eq([1, 0])
    end

    it "deletes on backspace" do
      area = described_class.new(["ab"])
      area.move_cursor(:end)
      area.handle_key(key(:backspace))
      expect(area.lines).to eq(["a"])
    end

    it "moves by word on the emacs keys" do
      area = described_class.new(["alpha beta"])
      area.handle_key(key("f", modifiers: [:alt]))
      expect(area.cursor).to eq([0, 6])
    end

    it "ignores a key release" do
      area = described_class.new
      expect(area.handle_key(key("a", kind: :release))).to be(false)
      expect(area.lines).to eq([""])
    end

    it "inserts pasted text" do
      area = described_class.new
      area.handle_key({ type: :paste, text: "hi" })
      expect(area.lines).to eq(["hi"])
    end
  end
end

# The review of the extension gems found the edges of the text area.
RSpec.describe "Ratatui::TextArea edges" do
  it "takes a whole paste back with one undo" do
    area = Ratatui::TextArea.new
    area.insert_str("abc")
    expect(area.text).to eq("abc")
    area.undo
    expect(area.text).to eq("")
  end

  it "takes a paste of many lines back with one undo" do
    area = Ratatui::TextArea.new
    area.insert_str("a\nb\nc")
    area.undo
    expect(area.lines).to eq([""])
  end

  it "deletes a word of one character" do
    area = Ratatui::TextArea.new(["x"])
    area.delete_next_word
    expect(area.lines).to eq([""])
  end

  it "draws the text before a word that is too long" do
    buffer = Ratatui::Buffer.empty(Ratatui::Rect.new(0, 0, 4, 3))
    text = Ratatui::TextArea.new(["a abcdef"])
    text.word_wrap = true
    text.render(buffer, Ratatui::Rect.new(0, 0, 4, 3))
    expect(buffer.cell(0, 0).symbol).to eq("a")
    expect(buffer.cell(1, 0).symbol).to eq(" ")
    expect(buffer.cell(0, 1).symbol).to eq("a")
    expect(buffer.cell(0, 2).symbol).to eq("e")
  end

  it "keeps the cursor inside the area" do
    buffer = Ratatui::Buffer.empty(Ratatui::Rect.new(0, 0, 10, 2))
    text = Ratatui::TextArea.new(%w[one two three])
    text.move_cursor(:end)
    text.render(buffer, Ratatui::Rect.new(0, 0, 10, 2))
    row, column = text.cursor
    drawn = row - text.scroll
    expect(drawn).to be >= 0
    expect(drawn).to be < 2
    expect(buffer.cell(0, drawn).symbol).not_to eq(" ")
  end
end

# The second review of the extension gems found the edges of the selection.
RSpec.describe "Ratatui::TextArea selection edges" do
  let(:area) { Ratatui::Rect.new(0, 0, 10, 3) }

  it "draws a selection without a selection style" do
    buffer = Ratatui::Buffer.empty(area)
    text = Ratatui::TextArea.new(["abc"])
    text.select_all
    expect { text.render(buffer, area) }.not_to raise_error
    expect(buffer.cell(0, 0).symbol).to eq("a")
  end

  it "marks the selected text with the selection style" do
    buffer = Ratatui::Buffer.empty(area)
    text = Ratatui::TextArea.new(["abc"])
    text.selection_style = Ratatui::Style.new.bg(:blue)
    text.select_all
    text.render(buffer, area)
    expect(buffer.cell(0, 0).style.bg).to eq(Ratatui::Color.named(:blue))
  end

  it "keeps the cursor inside the area" do
    text = Ratatui::TextArea.new(["abcd"])
    text.move_cursor(:end)
    x, y = text.cursor_position(Ratatui::Rect.new(0, 0, 4, 1))
    expect(x).to eq(3)
    expect(y).to eq(0)
  end

  it "says that a move at the end of the text changed nothing" do
    text = Ratatui::TextArea.new(["ab"])
    text.move_cursor(:end)
    expect(text.move_cursor(:forward)).to be(false)
  end

  it "keeps the selection when a line is merged" do
    text = Ratatui::TextArea.new(%w[one two])
    text.move_cursor(:down)
    text.start_selection
    text.delete_char
    expect { text.selected_text }.not_to raise_error
    expect(text.lines).to eq(["onetwo"])
  end

  it "does not record an edit when nothing was deleted" do
    text = Ratatui::TextArea.new
    text.delete_char
    expect(text.redo_edit).to be(false)
  end
end

RSpec.describe "TextArea review boundaries" do
  # allium: default/no-op-history
  it "preserves populated redo across no-op line deletions" do
    [:delete_line_by_head, :delete_line_by_end].each do |operation|
      text = Ratatui::TextArea.new
      text.insert_str("x")
      text.undo
      text.public_send(operation)
      expect(text.redo_edit).to be(true)
      expect(text.lines).to eq(["x"])
    end
  end

  # allium: default/merge-anchor
  it "translates a backward-merged selection anchor to the join" do
    text = Ratatui::TextArea.new(%w[one two])
    text.move_cursor(:down)
    text.start_selection
    text.delete_char
    expect(text.selection).to eq([[0, 3], [0, 3]])
    expect(text.selected_text).to eq("")
  end

  # allium: default/merge-anchor
  it "translates a forward-merged selection anchor by the join offset" do
    text = Ratatui::TextArea.new(%w[one two])
    text.move_cursor(:down)
    text.start_selection
    text.move_cursor(:up)
    text.move_cursor(:end)
    text.delete_next_char
    expect(text.selection).to eq([[0, 3], [0, 3]])
    expect(text.selected_text).to eq("")
  end

  # allium: default/gutter-bounds
  it "clips a line-number gutter to narrow and empty target rectangles" do
    buffer = Ratatui::Buffer.filled(Ratatui::Rect.new(0, 0, 8, 2), Ratatui::Cell.new("X"))
    text = Ratatui::TextArea.new(["a"], line_numbers: true)
    text.render(buffer, Ratatui::Rect.new(2, 1, 1, 1))
    expect(buffer.lines).to eq(["XXXXXXXX", "XX1XXXXX"])
    text.render(buffer, Ratatui::Rect.new(4, 0, 0, 1))
    expect(buffer.lines).to eq(["XXXXXXXX", "XX1XXXXX"])
  end

  # allium: default/changed-result
  it "reports only actual changes from key and paste events" do
    text = Ratatui::TextArea.new(["abc"])
    expect(text.handle_key(type: :key, key: :left)).to be(false)
    expect(text.handle_key(type: :paste, text: "")).to be(false)
    expect(text.handle_key(type: :key, key: :right)).to be(true)
    expect(text.handle_key(type: :key, key: "e", modifiers: [:ctrl])).to be(true)
    expect(text.handle_key(type: :key, key: "e", modifiers: [:ctrl])).to be(false)
  end
end

RSpec.describe "TextArea layout reuse" do
  it "reuses unchanged layouts but observes mutations through exposed lines" do
    text = Ratatui::TextArea.new([+"abcdef"])
    area = Ratatui::Rect.new(0, 0, 4, 2)
    first = text.send(:visual_rows, area)
    expect(text.send(:visual_rows, area)).to equal(first)
    text.lines.first.replace("xyz")
    expect(text.send(:visual_rows, area).map { |row| row[:text] }).to eq(["xyz"])
    text.lines << "next"
    expect(text.send(:visual_rows, area).size).to eq(2)
    text.lines.reverse!
    expect(text.send(:visual_rows, area).first[:text]).to eq("next")
  end

  it "invalidates layout for width, wrapping, gutters and undo" do
    text = Ratatui::TextArea.new(["a bcdef"])
    area = Ratatui::Rect.new(0, 0, 4, 3)
    original = text.send(:visual_rows, area)
    text.word_wrap = true
    expect(text.send(:visual_rows, area)).not_to equal(original)
    wrapped = text.send(:visual_rows, area)
    text.line_numbers = true
    expect(text.send(:visual_rows, area)).not_to equal(wrapped)
    expect(text.send(:visual_rows, Ratatui::Rect.new(0, 0, 8, 3))).not_to equal(wrapped)
    text.insert_str("z")
    expect(text.send(:visual_rows, area).first[:text]).to start_with("z")
    text.undo
    expect(text.send(:visual_rows, area).first[:text]).to start_with("a")
  end
end

RSpec.describe "TextArea visible rendering" do
  it "paints only the visible window while following a far-away cursor" do
    text = Ratatui::TextArea.new(Array.new(1000) { |i| "row#{i}" })
    text.move_cursor(:doc_end)
    target = Ratatui::Buffer.empty(Ratatui::Rect.new(0, 0, 20, 3))
    expect(text).to receive(:draw_row).exactly(3).times.and_call_original
    text.render(target, target.area)
    expect(target.lines.map(&:strip)).to eq(%w[row997 row998 row999])
  end
end

RSpec.describe "TextArea display-cell containment" do
  it "never paints wide text outside a narrow subrectangle with or without a gutter" do
    [false, true].product([false, true]).each do |numbers, styled|
      target = Ratatui::Buffer.filled(Ratatui::Rect.new(0, 0, 8, 2), Ratatui::Cell.new("#"))
      text = Ratatui::TextArea.new(["界a"], line_numbers: numbers)
      text.cursor_line_style = Ratatui::Style.new.fg(:red) if styled
      area = Ratatui::Rect.new(1, 0, numbers ? 4 : 2, 1)
      text.render(target, area)
      expect(target.cell(area.right, 0).symbol).to eq("#")
      expect(target.cell(0, 0).symbol).to eq("#")
      expect(target.lines.last).to eq("########")
    end
  end
end

RSpec.describe "TextArea styled graphemes" do
  it "keeps combining marks with their glyph rather than overwriting the next cell" do
    text = Ratatui::TextArea.new(["e\u0301a"])
    text.cursor_line_style = Ratatui::Style.new.fg(:red)
    target = Ratatui::Buffer.empty(Ratatui::Rect.new(0, 0, 3, 1))
    text.render(target, target.area)
    expect(target.cell(0, 0).symbol).to eq("e\u0301")
    expect(target.cell(1, 0).symbol).to eq("a")
  end
end

RSpec.describe "TextArea Unicode boundaries" do
  it "moves and deletes complete graphemes while keeping codepoint cursor offsets" do
    ["e\u0301", "👩‍💻"].each do |cluster|
      text = Ratatui::TextArea.new([cluster + "a"])
      text.move_cursor(:forward)
      expect(text.cursor).to eq([0, cluster.length])
      text.delete_char
      expect(text.text).to eq("a")
      text.undo
      expect(text.text).to eq(cluster + "a")
      expect(text.cursor).to eq([0, cluster.length])
      text.move_cursor(:back)
      expect(text.cursor).to eq([0, 0])
      text.delete_next_char
      expect(text.text).to eq("a")
    end
  end

  it "wraps wide glyphs in display cells and reports cursor display coordinates" do
    text = Ratatui::TextArea.new(["界a界b"])
    area = Ratatui::Rect.new(2, 1, 3, 3)
    target = Ratatui::Buffer.empty(Ratatui::Rect.new(0, 0, 8, 5))
    expect(text.send(:visual_rows, area).map { |row| row[:text] }).to eq(["界a", "界b"])
    text.move_cursor(:forward)
    expect(text.cursor_position(area)).to eq([4, 1])
    text.render(target, area)
    expect(target.cell(2, 1).symbol).to eq("界")
    expect(target.cell(2, 2).symbol).to eq("界")
  end
end

RSpec.describe "TextArea Unicode navigation state" do
  it "snaps vertical movement away from the middle of a grapheme" do
    text = Ratatui::TextArea.new(["x", "e\u0301a"])
    text.move_cursor(:end)
    text.move_cursor(:down)
    expect(text.cursor).to eq([1, 0])
    text.delete_next_char
    expect(text.text).to eq("x\na")
  end

  it "keeps the cursor on a cluster boundary after inserting a joining mark" do
    text = Ratatui::TextArea.new(["e"])
    text.move_cursor(:end)
    text.insert_str("\u0301")
    expect(text.cursor).to eq([0, 2])
    text.delete_char
    expect(text.text).to eq("")
  end
end

RSpec.describe "TextArea word-wrap display width" do
  it "preserves wide text while limiting each wrapped row to display cells" do
    text = Ratatui::TextArea.new(["界界 界a"], word_wrap: true)
    rows = text.send(:visual_rows, Ratatui::Rect.new(0, 0, 3, 5))
    expect(rows.map { |row| row[:text] }.join).to eq("界界 界a")
    expect(rows.all? { |row| Ratatui::Span.raw(row[:text]).width <= 3 }).to be(true)
  end
end

RSpec.describe "TextArea word-wrap grapheme boundaries" do
  it "never splits a combining cluster while breaking an oversized word" do
    cluster = "e\u0301"
    text = Ratatui::TextArea.new([cluster * 5], word_wrap: true)
    rows = text.send(:visual_rows, Ratatui::Rect.new(0, 0, 3, 4))
    expect(rows.map { |row| row[:text] }).to eq([cluster * 3, cluster * 2])
  end
end

RSpec.describe "TextArea Unicode insertion boundary" do
  it "places the cursor after a newly joined cluster when insertion joins following text" do
    text = Ratatui::TextArea.new(["\u0301a"])
    text.insert_str("e")
    expect(text.cursor).to eq([0, 2])
    text.delete_char
    expect(text.text).to eq("a")
  end
end

RSpec.describe "TextArea Unicode invariant probes" do
  it "keeps cursor positions on grapheme boundaries through mixed edits and history" do
    random = Random.new(42)
    text = Ratatui::TextArea.new(["e\u0301界👩‍💻", "abc"])
    actions = [:forward, :back, :up, :down, :head, :end, :doc_start, :doc_end]
    200.times do
      case random.rand(6)
      when 0 then text.move_cursor(actions.sample(random: random))
      when 1 then text.insert_str(["x", "\u0301", "界", "👩‍💻"].sample(random: random))
      when 2 then text.delete_char
      when 3 then text.delete_next_char
      when 4 then text.undo
      when 5 then text.redo_edit
      end
      row, col = text.cursor
      boundaries = [0]
      text.lines.fetch(row).scan(/\X/).each { |cluster| boundaries << boundaries.last + cluster.length }
      expect(boundaries).to include(col)
    end
  end
end

RSpec.describe "TextArea Unicode seam regressions" do
  it "preserves literal multiline paste before a combining-leading suffix" do
    text = Ratatui::TextArea.new(["\u0301a"])
    text.insert_str("e\nx")
    expect(text.lines).to eq(["e", "x\u0301a"])
  end

  it "snaps both newline joins to the end of a newly joined cluster" do
    [:delete_char, :delete_next_char].each do |operation|
      text = Ratatui::TextArea.new(["e", "\u0301a"])
      operation == :delete_char ? text.move_cursor(:down) : text.move_cursor(:end)
      text.public_send(operation)
      expect(text.text).to eq("e\u0301a")
      expect(text.cursor).to eq([0, 2])
      text.undo
      expect(text.lines).to eq(["e", "\u0301a"])
      text.redo_edit
      expect(text.cursor).to eq([0, 2])
    end
  end

  it "keeps whitespace combining clusters intact during word wrapping" do
    text = Ratatui::TextArea.new(["a \u0301b"], word_wrap: true)
    rows = text.send(:visual_rows, Ratatui::Rect.new(0, 0, 2, 3))
    expect(rows.map { |row| row[:text] }).to eq(["a \u0301", "b"])
  end

  it "does not let exposed mutable strings change earlier undo snapshots" do
    original = +"ab"
    text = Ratatui::TextArea.new([original])
    text.insert_str("x")
    original.replace("zz")
    text.undo
    expect(text.text).to eq("ab")
  end
end

RSpec.describe "TextArea selection and empty cursor policy" do
  it "cancels selection for content edits other than translated line joins" do
    text = Ratatui::TextArea.new(%w[ab cd])
    text.move_cursor(:down)
    text.start_selection
    text.move_cursor(:doc_start)
    text.insert_newline
    expect(text.selection).to be_nil
    text = Ratatui::TextArea.new(["abc"])
    text.select_all
    text.move_cursor(:doc_start)
    text.delete_line_by_end
    expect(text.selection).to be_nil
  end

  it "refuses cursor coordinates when no visible cell exists" do
    text = Ratatui::TextArea.new(["a"])
    expect { text.cursor_position(Ratatui::Rect.new(2, 1, 0, 1)) }.to raise_error(ArgumentError)
    expect { text.cursor_position(Ratatui::Rect.new(2, 1, 2, 0)) }.to raise_error(ArgumentError)
  end
end

RSpec.describe "TextArea deletion seam invariants" do
  it "normalizes newly formed flag clusters after either deletion direction" do
    [:delete_char, :delete_next_char].each do |operation|
      text = Ratatui::TextArea.new(["🇦x🇧"])
      text.move_cursor(:forward)
      text.move_cursor(:forward) if operation == :delete_char
      text.public_send(operation)
      expect(text.text).to eq("🇦🇧")
      expect(text.cursor).to eq([0, 2])
    end
  end

  it "never leaves part of punctuation-attached combining clusters after word deletion" do
    text = Ratatui::TextArea.new([".\u0301"])
    text.delete_next_word
    expect(text.text).to eq("")
    text = Ratatui::TextArea.new([".\u0301"])
    text.move_cursor(:end)
    text.delete_word
    expect(text.text).to eq("")
  end
end

RSpec.describe "TextArea broad Unicode state probe" do
  it "keeps cursor and selection endpoints valid across all edit families" do
    random = Random.new(137)
    text = Ratatui::TextArea.new(["🇦x🇧", "e\u0301.\u0301👩‍💻", "tail"])
    moves = [:forward, :back, :up, :down, :head, :end, :doc_start, :doc_end, :word_forward, :word_back]
    500.times do
      case random.rand(11)
      when 0 then text.move_cursor(moves.sample(random: random))
      when 1 then text.insert_str(["e\nx", "\u0301", "🇦", "👩‍💻"].sample(random: random))
      when 2 then text.delete_char
      when 3 then text.delete_next_char
      when 4 then text.undo
      when 5 then text.redo_edit
      when 6 then text.insert_newline
      when 7 then text.start_selection
      when 8 then text.delete_word
      when 9 then text.delete_next_word
      when 10 then text.delete_line_by_end
      end
      endpoints = [text.cursor] + Array(text.selection)
      endpoints.each do |row, col|
        expect(row).to be_between(0, text.lines.length - 1)
        boundaries = [0]
        text.lines.fetch(row).scan(/\X/).each { |cluster| boundaries << boundaries.last + cluster.length }
        expect(boundaries).to include(col)
      end
    end
  end
end

RSpec.describe "TextArea navigation progress and viewport queries" do
  it "moves forward past punctuation and whitespace attached combining marks" do
    { ".\u0301 hello" => 3, " \u0301a" => 2 }.each do |line, expected|
      text = Ratatui::TextArea.new([line])
      text.move_cursor(:word_forward)
      expect(text.cursor).to eq([0, expected])
    end
  end

  it "synchronizes cursor queries after navigation without requiring another render" do
    text = Ratatui::TextArea.new(%w[a b c])
    area = Ratatui::Rect.new(2, 1, 4, 1)
    target = Ratatui::Buffer.empty(Ratatui::Rect.new(0, 0, 8, 4))
    text.move_cursor(:doc_end)
    text.render(target, area)
    text.move_cursor(:doc_start)
    expect(text.cursor_position(area)).to eq([2, 1])
    text.move_cursor(:doc_end)
    expect(text.cursor_position(area)).to eq([3, 1])
  end
end

RSpec.describe "TextArea ASCII grapheme exception" do
  it "deletes embedded CRLF as one grapheme and restores it through history" do
    text = Ratatui::TextArea.new(["\r\nx"])
    text.move_cursor(:forward)
    expect(text.cursor).to eq([0, 2])
    text.delete_char
    expect(text.text).to eq("x")
    expect(text.cursor).to eq([0, 0])
    text.undo
    expect(text.text).to eq("\r\nx")
    text.redo_edit
    expect(text.text).to eq("x")
  end
end

RSpec.describe "TextArea escaped mutable document" do
  it "keeps returned line references live across internal edits and invalidates cached layout" do
    text = Ratatui::TextArea.new([+"ab", +"cd"])
    escaped = text.lines
    text.insert_str("x")
    expect(escaped).to equal(text.lines)
    escaped.last.replace("changed")
    area = Ratatui::Rect.new(0, 0, 20, 3)
    expect(text.send(:visual_rows, area).last[:text]).to eq("changed")
  end
end

RSpec.describe "TextArea viewport-local layout" do
  it "does not wrap the invisible document tail when rendering its first page" do
    text = Ratatui::TextArea.new(Array.new(1000) { |i| "row#{i}" })
    target = Ratatui::Buffer.empty(Ratatui::Rect.new(0, 0, 20, 3))
    wrapped = 0
    allow(text).to receive(:wrap_line).and_wrap_original do |method, *args|
      wrapped += 1
      method.call(*args)
    end
    text.render(target, target.area)
    text.cursor_position(target.area)
    expect(target.lines.map(&:strip)).to eq(%w[row0 row1 row2])
    expect(wrapped).to be <= 6
  end

  it "keeps end navigation and mutable first-page text correct" do
    text = Ratatui::TextArea.new(Array.new(100) { |i| +"row#{i}" })
    area = Ratatui::Rect.new(1, 1, 10, 2)
    target = Ratatui::Buffer.empty(Ratatui::Rect.new(0, 0, 12, 4))
    text.move_cursor(:doc_end)
    text.render(target, area)
    expect(text.cursor_position(area)).to eq([6, 2])
    text.move_cursor(:doc_start)
    text.lines.first.replace("changed")
    text.render(target, area)
    expect(target.cell(1, 1).symbol).to eq("c")
    expect(text.cursor_position(area)).to eq([1, 1])
  end
end

RSpec.describe "TextArea CRLF seam normalization" do
  it "normalizes newly formed CRLF through both insertion APIs and deletions" do
    [:insert_str, :insert_char].each do |method|
      text = Ratatui::TextArea.new(["\nx"])
      text.public_send(method, "\r")
      expect(text.cursor).to eq([0, 2])
      text.undo
      text.redo_edit
      expect(text.cursor).to eq([0, 2])
    end
    [:delete_char, :delete_next_char].each do |method|
      text = Ratatui::TextArea.new(["\rx\n"])
      text.move_cursor(:forward)
      text.move_cursor(:forward) if method == :delete_char
      text.public_send(method)
      expect(text.text).to eq("\r\n")
      expect(text.cursor).to eq([0, 2])
    end
  end
end

RSpec.describe "TextArea owned document snapshots" do
  it "does not share constructor strings and keeps escaped line references mutable" do
    input = +"ab"
    text = Ratatui::TextArea.new([input])
    input.replace("outside")
    expect(text.text).to eq("ab")
    escaped = text.lines
    escaped.first.replace("changed")
    text.insert_str("x")
    text.undo
    expect(text.text).to eq("changed")
    expect { text.lines.first.replace("again") }.not_to raise_error
  end
end

RSpec.describe "TextArea retained document identity" do
  it "keeps escaped arrays live through clear, undo and redo" do
    text = Ratatui::TextArea.new(["ab"])
    exposed = text.lines
    text.insert_str("x")
    text.undo
    expect(exposed).to equal(text.lines)
    expect(exposed).to eq(["ab"])
    text.redo_edit
    expect(exposed).to eq(["xab"])
    text.clear
    expect(exposed).to eq([""])
    exposed.first.replace("changed")
    expect(text.text).to eq("changed")
  end
end

RSpec.describe "TextArea cleared derived cache" do
  it "rebuilds missing rows even when revision and width remain the same" do
    text = Ratatui::TextArea.new(["abc"])
    area = Ratatui::Rect.new(0, 0, 4, 2)
    text.send(:viewport_rows, area)
    text.instance_variable_set(:@viewport_rows, nil)
    expect(text.send(:viewport_rows, area).first[:text]).to eq("abc")
  end
end

RSpec.describe "TextArea equal-content viewport reuse" do
  it "reuses rows after edits return owned text to identical contents" do
    text = Ratatui::TextArea.new(["abc"])
    area = Ratatui::Rect.new(0, 0, 4, 2)
    first = text.send(:viewport_rows, area)
    text.insert_str("x")
    text.delete_char
    expect(text.send(:viewport_rows, area)).to equal(first)
  end
end

RSpec.describe "TextArea immutable untouched rows" do
  it "keeps historical rows isolated through every internal content edit" do
    text = Ratatui::TextArea.new(["first", "middle", "last"])
    text.move_cursor(:down)
    text.insert_str("x\ny")
    text.undo
    expect(text.text).to eq("first\nmiddle\nlast")
    text.redo_edit
    text.clear
    text.undo
    expect(text.text).to eq("first\nx\nymiddle\nlast")
  end
end

RSpec.describe "TextArea internal snapshot string ownership" do
  it "freezes every internally produced row before sharing it with history" do
    text = Ratatui::TextArea.new(%w[first middle last])
    [:insert_newline, :delete_char, :delete_next_char, :delete_word, :delete_next_word,
     :delete_line_by_head, :delete_line_by_end, :clear].each do |operation|
      text.public_send(operation)
      state = text.send(:snapshot)
      expect(state[:lines].all?(&:frozen?)).to be(true)
      text.undo
    end
  end
end

RSpec.describe "TextArea multiline literal paste" do
  it "splices a large paste once and keeps exact undo and redo state" do
    text = Ratatui::TextArea.new(["suffix"])
    paste = Array.new(100) { "界e\u0301" * 20 }.join("\n")
    text.insert_str(paste)
    expect(text.text).to eq(paste + "suffix")
    text.undo
    expect(text.text).to eq("suffix")
    text.redo_edit
    expect(text.text).to eq(paste + "suffix")
  end
end

# allium: docs/requirements/extension-hotpaths.allium default styled-equivalence
RSpec.describe "TextArea styled rows" do
  def expected_cells(line, width, base, selected, from, to)
    column = offset = 0
    line.grapheme_clusters.each_with_object({}) do |cluster, cells|
      glyph = Ratatui::Span.raw(cluster).width
      break cells if column + glyph > width

      style = (from...to).cover?(offset) ? base.patch(selected) : base
      cells[column] = [cluster, Ratatui::Cell.new(cluster).set_style(style).style]
      column += glyph
      offset += cluster.length
    end
  end

  it "gives every grapheme the base, cursor line and selection styles" do
    style = Ratatui::Style.new.fg(:green).add_modifier(:bold)
    line_style = Ratatui::Style.new.bg(:black)
    selected = Ratatui::Style.new.bg(:blue)
    compared = 0
    ["abcdefgh", "a界b한글c", "e\u0301x👩‍💻yz"].each do |line|
      starts = line.grapheme_clusters.each_with_object([0]) { |cluster, all| all << (all.last + cluster.length) }
      starts.combination(2) do |from, to|
        [3, 4, 12].each do |width|
          area = Ratatui::Rect.new(1, 0, width, 1)
          buffer = Ratatui::Buffer.filled(Ratatui::Rect.new(0, 0, 14, 1), Ratatui::Cell.new("#").set_bg(:red))
          text = Ratatui::TextArea.new([line])
          text.style = style
          text.cursor_line_style = line_style
          text.selection_style = selected
          allow(text).to receive(:selection).and_return([[0, from], [0, to]])
          text.render(buffer, area)
          expected = expected_cells(line, width, style.patch(line_style), selected, from, to)
          drawn = expected.to_h { |x, _| [x, [buffer.cell(x + 1, 0).symbol, buffer.cell(x + 1, 0).style]] }
          expect(drawn).to eq(expected), "differs for #{[line, from, to, width]}"
          expect(buffer.cell(0, 0).symbol).to eq("#")
          expect(buffer.cell(width + 1, 0).symbol).to eq("#")
          compared += 1
        end
      end
    end
    expect(compared).to be > 200
  end

  it "draws a selected row with at most three native calls" do
    area = Ratatui::Rect.new(0, 0, 40, 1)
    buffer = Ratatui::Buffer.empty(area)
    text = Ratatui::TextArea.new(["abcdefghijklmnopqrstuvwxyz"])
    text.selection_style = Ratatui::Style.new.bg(:blue)
    allow(text).to receive(:selection).and_return([[0, 3], [0, 9]])
    expect(buffer).to receive(:set_string).exactly(3).times.and_call_original
    expect(buffer).not_to receive(:set_cell)
    text.render(buffer, area)
  end
end

# allium: docs/requirements/extension-hotpaths.allium default editing-cost
RSpec.describe "TextArea incremental layout" do
  def fresh(text, area)
    copy = Ratatui::TextArea.new(text.text.split("\n", -1), word_wrap: text.word_wrap, line_numbers: text.line_numbers)
    copy.instance_variable_set(:@lines, copy.text.empty? ? [""] : copy.instance_variable_get(:@lines))
    copy.instance_variable_set(:@row, text.cursor[0])
    copy.instance_variable_set(:@col, text.cursor[1])
    [copy.send(:viewport_rows, area), copy.cursor_position(area)[0]]
  end

  words = ["a", " ", "  ", "word", "한글 ", "界", "e\u0301", "👩‍💻", "\t", "x-y_z ", "\n", "long" * 9, "\u0301", "\r"]
  moves = %i[forward back up down head end doc_start doc_end word_forward word_back]

  4.times do |seed|
    it "equals a fresh layout after every one of many edits, seed #{seed}" do
      random = Random.new(seed)
      text = Ratatui::TextArea.new(Array.new(30) { |i| "#{i} " + words.reject { |w| w =~ /[\n\r]/ }.sample(4, random: random).join })
      areas = [Ratatui::Rect.new(0, 0, 7, 4), Ratatui::Rect.new(2, 1, 20, 6), Ratatui::Rect.new(0, 0, 2, 3)]
      area = areas.first
      400.times do |step|
        case random.rand(14)
        when 0..3 then text.insert_str(words.sample(random: random))
        when 4 then text.delete_char
        when 5 then text.delete_next_char
        when 6 then text.insert_newline
        when 7 then text.undo
        when 8 then text.redo_edit
        when 9, 10 then text.move_cursor(moves.sample(random: random))
        when 11 then area = areas.sample(random: random)
        when 12 then text.word_wrap = random.rand(2).zero?
        when 13
          if seed.odd?
            text.lines[random.rand(text.lines.size)] << "!"
          else
            text.line_numbers = random.rand(2).zero?
          end
        end
        rows, column = fresh(text, area)
        expect(text.send(:viewport_rows, area)).to eq(rows), "rows differ at step #{step}"
        expect(text.cursor_position(area)[0]).to eq(column), "cursor differs at step #{step}"
      end
    end
  end

  [false, true].each do |escaped|
    it "wraps only the edited line at the end of a document#{" with exposed lines" if escaped}" do
      text = Ratatui::TextArea.new(Array.new(500) { |i| "row#{i} 한글 words" })
      text.lines if escaped
      area = Ratatui::Rect.new(0, 0, 20, 5)
      text.move_cursor(:doc_end)
      text.cursor_position(area)
      wrapped = 0
      allow(text).to receive(:wrap_line).and_wrap_original { |method, *args| (wrapped += 1) && method.call(*args) }
      text.insert_str("x")
      text.cursor_position(area)
      expect(wrapped).to eq(1)
      text.move_cursor(:up)
      text.cursor_position(area)
      expect(wrapped).to eq(1)
      text.move_cursor(:down)
      text.insert_newline
      text.cursor_position(area)
      expect(wrapped).to be <= 4
    end
  end

  it "keeps laid out text apart from exposed lines" do
    [false, true].each do |wrap|
      text = Ratatui::TextArea.new(["abc"], word_wrap: wrap)
      area = Ratatui::Rect.new(0, 0, 5, 1)
      exposed = text.lines
      text.send(:viewport_rows, area)
      exposed[0] << "d"
      exposed.replace(["abc", "z"])
      text.move_cursor(:down)
      expect(text.send(:viewport_rows, area).map { |row| row[:text] }).to eq(%w[abc z])
    end
  end

  it "splits printable ASCII like the grapheme path" do
    text = Ratatui::TextArea.new
    random = Random.new(7)
    300.times do
      line = Array.new(random.rand(40)) { ["a", "b", " ", " ", "-", "~"].sample(random: random) }.join
      width = random.rand(1..9)
      # A letter outside ASCII makes the same cells take the grapheme path.
      [false, true].each do |wrap|
        text.word_wrap = wrap
        pieces = text.send(:wrap_line, line, width)
        slow = text.send(:wrap_line, line.tr("a", "é"), width)
        expect(pieces.map { |piece| piece.merge(text: piece[:text].tr("a", "é")) }).to eq(slow), "#{line.inspect} at #{width}"
      end
    end
  end
end

# allium: docs/requirements/extension-hotpaths.allium default history-memory
RSpec.describe "TextArea history" do
  def state(text) = [text.text, text.cursor, text.instance_variable_get(:@anchor)]

  6.times do |seed|
    it "undoes and redoes like whole snapshots, seed #{seed}" do
      random = Random.new(seed)
      text = Ratatui::TextArea.new(Array.new(6) { |i| "line #{i} 한글" })
      done = []
      undone = []
      edits = [
        -> { text.insert_str(["x", "한", "a\nb\n", "\n", "\u0301", "p\r"].sample(random: random)) },
        -> { text.insert_newline }, -> { text.delete_char }, -> { text.delete_next_char },
        -> { text.delete_line_by_head }, -> { text.delete_line_by_end }, -> { text.delete_word },
        -> { text.delete_next_word }, -> { text.insert_char("z") },
        -> { text.clear if random.rand(8).zero? }
      ]
      500.times do |step|
        text.lines if seed.odd? && step == 250
        before = state(text)
        entries = text.instance_variable_get(:@history).size
        case random.rand(10)
        when 0, 1
          expect(text.undo).to eq(!done.empty?)
          (undone << before) && expect(state(text)).to(eq(done.pop), "undo at step #{step}") unless done.empty?
        when 2
          expect(text.redo_edit).to eq(!undone.empty?)
          (done << before) && expect(state(text)).to(eq(undone.pop), "redo at step #{step}") unless undone.empty?
        when 3, 4 then text.move_cursor(%i[up down forward back head end doc_end].sample(random: random))
        when 5 then random.rand(2).zero? ? text.start_selection : text.cancel_selection
        else
          edits.sample(random: random).call
          if text.instance_variable_get(:@history).size > entries
            done << before
            undone.clear
          end
        end
      end
      until done.empty?
        text.undo
        expect(state(text)).to eq(done.pop)
      end
      expect(text.undo).to be(false)
    end
  end

  edits = {
    insert_str: ["a\nb"], insert_char: ["z"], insert_newline: [], delete_char: [], delete_next_char: [],
    delete_line_by_head: [], delete_line_by_end: [], delete_word: [], delete_next_word: [], clear: []
  }

  it "covers every public edit" do
    recording = Ratatui::TextArea.public_instance_methods(false).select do |name|
      name.to_s.match?(/\A(insert|delete|clear)/)
    end
    expect(edits.keys).to match_array(recording)
  end

  edits.each do |name, arguments|
    it "undoes #{name} from the head, middle and end of a line" do
      [[0, 0], [1, 0], [1, 2], [1, 5], [2, 5]].each do |row, column|
        text = Ratatui::TextArea.new(["one 1", "two 2", "six 6"])
        row.times { text.move_cursor(:down) }
        column.times { text.move_cursor(:forward) }
        before = state(text)
        text.public_send(name, *arguments)
        after = state(text)
        next if after == before

        text.undo
        expect(state(text)).to eq(before), "undo at #{[row, column]}"
        text.redo_edit
        expect(state(text)).to eq(after), "redo at #{[row, column]}"
      end
    end
  end

  it "keeps whole states when the lines are exposed and changed from outside" do
    text = Ratatui::TextArea.new(%w[a b c])
    text.insert_str("1")
    text.move_cursor(:down)
    text.insert_str("2")
    text.undo
    text.lines << "outside"
    text.lines[0] << "!"
    text.redo_edit
    expect(text.text).to eq("1a\nb2\nc")
    text.undo
    expect(text.text).to eq("1a!\nb\nc\noutside")
    text.undo
    expect(text.text).to eq("a\nb\nc")
  end

  it "does not keep the document again for every edit" do
    require "objspace"
    text = Ratatui::TextArea.new(Array.new(1000) { |i| "row #{i}" })
    text.move_cursor(:doc_end)
    text.insert_str("x")
    GC.start
    before = ObjectSpace.memsize_of_all
    500.times { text.insert_str("x") }
    GC.start
    expect(ObjectSpace.memsize_of_all - before).to be < 500 * 1000
  end
end

# allium: docs/requirements/extension-hotpaths.allium default cluster-width
RSpec.describe "TextArea grapheme widths" do
  it "agree with Span for every character of the basic plane" do
    text = Ratatui::TextArea.new
    wrong = [*0..0xD7FF, *0xE000..0xFFFF].reject do |code|
      character = [code].pack("U")
      text.send(:cluster_width, character) == Ratatui::Span.raw(character).width
    end
    expect(wrong).to eq([])
  end

  it "agree with Span for clusters of several characters" do
    text = Ratatui::TextArea.new
    ["e\u0301", "한\u0301", "👩‍💻", "界\uFE0F", "\u1112\u1161\u11AB", "a\u200D", "\r\n", "🇰🇷"].each do |cluster|
      expect(text.send(:cluster_width, cluster)).to eq(Ratatui::Span.raw(cluster).width)
    end
  end
end

# allium: docs/requirements/extension-hotpaths.allium default cluster-width
RSpec.describe "TextArea lines of one character graphemes" do
  it "take text in another encoding" do
    text = Ratatui::TextArea.new(["한글 abc".encode("EUC-KR")])
    area = Ratatui::Rect.new(0, 0, 4, 2)
    expect(text.send(:viewport_rows, area).map { |row| row[:text].encode("UTF-8") }).to eq(["한글", " abc"])
    text.move_cursor(:forward)
    expect(text.cursor).to eq([0, 1])
  end

  it "are cut and wrapped like the grapheme scan" do
    text = Ratatui::TextArea.new
    random = Random.new(3)
    characters = ["a", " ", "~", "가", "힣", "각", "一", "鿿", "ぁ", "ヺ", "\u3099", "\u11A8", "\u1100", "\r", "\n", "\u200D", "\u0301", "é", "👩"]
    simple = 0
    2000.times do
      pool = random.rand(2).zero? ? characters.first(10) : characters
      line = Array.new(random.rand(12)) { pool.sample(random: random) }.join
      position = 0
      boundaries = [0] + line.scan(/\X/).map { |cluster| position += cluster.length }
      expect(text.send(:grapheme_boundaries, line)).to eq(boundaries), line.inspect
      simple += 1 if text.send(:single_characters?, line)

      width = random.rand(1..14)
      pieces = []
      line.scan(/\X/) do |cluster|
        cells = Ratatui::Span.raw(cluster).width
        pieces << [+"", 0] if pieces.empty? || (pieces.last[1] + cells > width && !pieces.last[0].empty?)
        pieces.last[0] << cluster
        pieces.last[1] += cells
      end
      expect(text.send(:wrap_display_cells, line, width, 0).map { |piece| piece[:text] }).to eq(pieces.map(&:first)), line.inspect
    end
    expect(simple).to be > 500
  end
end

# allium: docs/requirements/extension-hotpaths.allium default cluster-width
RSpec.describe "TextArea word wrapping of plain lines" do
  it "equals the grapheme path" do
    fast = Ratatui::TextArea.new([], word_wrap: true)
    slow = Ratatui::TextArea.new([], word_wrap: true)
    allow(slow).to receive_messages(single_characters?: false, printable_ascii?: false)
    random = Random.new(11)
    1500.times do
      line = Array.new(random.rand(25)) { ["a", "b", " ", " ", "가", "힣", "界", "ぁ", "\t", "é"][random.rand(random.rand(2).zero? ? 8 : 10)] }.join
      width = random.rand(1..12)
      expect(fast.send(:wrap_line, line, width)).to eq(slow.send(:wrap_line, line, width)), "#{line.inspect} at #{width}"
    end
  end

  it "clips like the grapheme path and returns a fitting row as it is" do
    fast = Ratatui::TextArea.new
    slow = Ratatui::TextArea.new
    allow(slow).to receive_messages(single_characters?: false, printable_ascii?: false)
    random = Random.new(12)
    1500.times do
      line = Array.new(random.rand(12)) { ["a", " ", "가", "界", "ヺ", "\t", "é", "e\u0301"].sample(random: random) }.join
      width = random.rand(0..14)
      expect(fast.send(:clip_display_cells, line, width)).to eq(slow.send(:clip_display_cells, line, width)), "#{line.inspect} at #{width}"
    end
    row = "한글 단어 abc"
    expect(fast.send(:clip_display_cells, row, 13)).to equal(row)
  end

  it "measures a plain Korean line without a native call" do
    text = Ratatui::TextArea.new([], word_wrap: true)
    expect(Ratatui::Span).not_to receive(:raw)
    expect(text.send(:wrap_line, "한글 단어 abc", 6).map { |piece| piece[:text] }).to eq(["한글 ", "단어 ", "abc"])
  end
end
