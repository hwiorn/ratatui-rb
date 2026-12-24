# frozen_string_literal: true

require "spec_helper"
require_relative "support/pty"

# REQ-RTUI-6: inside a draw block, cells already drawn can be read and given
# another style, and nothing else about them changes.
RSpec.describe "Ratatui::Frame cells" do
  let(:red) { Ratatui::Color.named(:red) }
  let(:blue) { Ratatui::Color.named(:blue) }
  let(:red_text) { Ratatui::Style.new.fg(:red) }
  let(:terminal) { Ratatui::Terminal.test(10, 2) }

  def paragraph(text, style: Ratatui::Style.new)
    Ratatui::Widgets::Paragraph.new(text).style(style)
  end

  # Draws `text` and hands the frame to the block while it is still valid.
  def drawing(text, style: Ratatui::Style.new)
    terminal.draw do |frame|
      frame.render_widget(paragraph(text, style: style), frame.area)
      yield frame
    end
  end

  it "reads the cell a widget has just drawn" do
    read = nil
    drawing("abc", style: Ratatui::Style.new.bg(:blue)) { |frame| read = frame.cell(1, 0) }
    expect(read).to be_a(Ratatui::Cell)
    expect([read.symbol, read.style.bg]).to eq(["b", blue])
  end

  it "shows the new colour on the final screen and keeps the character" do
    drawing("abc") { |frame| frame.set_cell_style(1, 0, red_text) }
    expect([terminal.cell(1, 0).symbol, terminal.cell(1, 0).style.fg]).to eq(["b", red])
    expect([terminal.cell(0, 0).style.fg, terminal.cell(2, 0).style.fg]).not_to include(red)
    expect(terminal.line(0)).to start_with("abc")
  end

  it "changes only what the style sets" do
    drawing("abc", style: Ratatui::Style.new.bg(:blue)) do |frame|
      frame.set_cell_style(1, 0, red_text)
      expect([frame.cell(1, 0).style.fg, frame.cell(1, 0).style.bg]).to eq([red, blue])
    end
    expect([terminal.cell(1, 0).style.fg, terminal.cell(1, 0).style.bg]).to eq([red, blue])
  end

  it "reads and restyles the cell at 0,0" do
    read = nil
    drawing("abc") do |frame|
      read = frame.cell(0, 0).symbol
      frame.set_cell_style(0, 0, red_text)
    end
    expect([read, terminal.cell(0, 0).symbol, terminal.cell(0, 0).style.fg]).to eq(["a", "a", red])
  end

  # A terminal takes the colour of a two column character from its first cell, so
  # that cell has to change for the new colour to be seen.
  it "restyles the whole wide character from its second half" do
    drawing("한a") do |frame|
      expect([frame.cell(0, 0).symbol, frame.cell(1, 0).symbol]).to eq(["한", " "])
      frame.set_cell_style(1, 0, red_text)
      expect([frame.cell(0, 0).style.fg, frame.cell(1, 0).style.fg]).to eq([red, red])
    end
    # The second cell is never sent to the screen, so only the first can show it.
    expect(terminal.cell(0, 0).style.fg).to eq(red)
    expect(terminal.cell(2, 0).style.fg).not_to eq(red)
    expect([terminal.cell(0, 0).symbol, terminal.line(0)]).to eq(["한", "한 a       "])
  end

  it "reads nil and refuses to write outside the area" do
    drawing("abc") do |frame|
      [[10, 0], [0, 2], [65_535, 65_535], [-1, 0], [0, -1]].each do |x, y|
        expect(frame.cell(x, y)).to be_nil, "cell(#{x}, #{y})"
        expect { frame.set_cell_style(x, y, red_text) }.to raise_error(ArgumentError, /outside/)
      end
    end
    cells = (0...10).to_a.product([0, 1]).map { |column, row| terminal.cell(column, row) }
    expect(cells.map { |cell| cell.style.fg }).not_to include(red)
    expect(terminal.lines).to eq(["abc       ", "          "])
  end

  it "rejects a style that is not a Ratatui::Style" do
    drawing("abc") do |frame|
      expect { frame.set_cell_style(0, 0, :red) }.to raise_error(TypeError, "expected a Ratatui::Style")
    end
  end

  def expect_outside_draw(frame)
    message = "Ratatui::Frame used outside of its draw block"
    expect { frame.cell(0, 0) }.to raise_error(RuntimeError, message)
    expect { frame.set_cell_style(0, 0, red_text) }.to raise_error(RuntimeError, message)
  end

  it "raises RuntimeError for a frame used after its draw block" do
    escaped = nil
    drawing("abc") { |frame| escaped = frame }
    expect_outside_draw(escaped)
    drawing("def") { expect_outside_draw(escaped) }
    expect(terminal.cell(0, 0).style.fg).not_to eq(red)
  end

  it "raises RuntimeError for a frame whose draw block raised" do
    escaped = nil
    expect { drawing("abc") { |frame| (escaped = frame) && raise("boom") } }.to raise_error("boom")
    expect_outside_draw(escaped)
  end

  it "changes 80 cells of a 120x40 screen within 1 ms" do
    screen = Ratatui::Terminal.test(120, 40)
    style = red_text
    seconds = Array.new(21) do
      spent = nil
      screen.draw do |frame|
        started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
        80.times { |x| frame.set_cell_style(x, 20, style) }
        spent = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
      end
      spent
    end
    expect(seconds.sort[10]).to be <= 0.001
    expect([screen.cell(0, 20).style.fg, screen.cell(79, 20).style.fg]).to eq([red, red])
  end

  it "sends the new colour to a real terminal", skip: (Gem.win_platform? && "needs a Unix PTY") do
    out = pty_run(<<~RUBY)
      t = Ratatui::Terminal.new
      t.draw do |f|
        f.render_widget(Ratatui::Widgets::Paragraph.new("abc"), f.area)
        f.set_cell_style(1, 0, Ratatui::Style.new.fg(:red))
      end
      t.close
    RUBY
    # 38;5;1 selects the red foreground; only control sequences may follow before "b".
    expect(out).to match(/a(\e\[[\d;]*[A-Za-z])*\e\[38;5;1[\d;]*m(\e\[[\d;]*[A-Za-z])*b/)
  end
end
