# frozen_string_literal: true

require "spec_helper"

# Review of the frame seam the extension gems draw with. These cases cover the
# edges the first seam spec did not: a frame that outlives its draw block, a
# terminal without a size, wide characters, snapshots and the styles around
# a written string.
RSpec.describe "Ratatui::Frame seam edges" do
  let(:terminal) { Ratatui::Terminal.test(6, 2) }

  def drawing
    terminal.draw { |frame| yield frame }
  end

  it "refuses a frame that is used after its draw block" do
    frame = nil
    drawing { |drawn| frame = drawn }
    expect { frame.set_cell(0, 0, Ratatui::Cell.new("x")) }.to raise_error(RuntimeError)
    expect { frame.set_string(0, 0, "x") }.to raise_error(RuntimeError)
    expect { frame.content }.to raise_error(RuntimeError)
  end

  it "raises for a negative coordinate" do
    expect { drawing { |frame| frame.set_cell(-1, 0, Ratatui::Cell.new("x")) } }
      .to raise_error(ArgumentError)
  end

  it "raises for a negative string coordinate" do
    expect { drawing { |frame| frame.set_string(-1, 0, "x") } }
      .to raise_error(ArgumentError)
  end

  it "raises an argument error for a coordinate that does not fit in a number" do
    expect { drawing { |frame| frame.set_cell(2**100, 0, Ratatui::Cell.new("x")) } }
      .to raise_error(ArgumentError)
  end

  it "raises an argument error for a string coordinate that does not fit in a number" do
    expect { drawing { |frame| frame.set_string(2**100, 0, "x") } }
      .to raise_error(ArgumentError)
  end

  it "raises a type error for a coordinate that is not a number" do
    expect { drawing { |frame| frame.set_cell("0", 0, Ratatui::Cell.new("x")) } }
      .to raise_error(TypeError)
  end

  it "raises when the text is not a string" do
    expect { drawing { |frame| frame.set_string(0, 0, 42) } }
      .to raise_error(TypeError)
  end

  it "raises for a cell outside the area of a terminal without a size" do
    small = Ratatui::Terminal.test(0, 0)
    expect { small.draw { |frame| frame.set_cell(0, 0, Ratatui::Cell.new("x")) } }
      .to raise_error(ArgumentError)
  end

  it "reads an empty content from a terminal without a size" do
    small = Ratatui::Terminal.test(0, 0)
    content = nil
    small.draw { |frame| content = frame.content }
    expect(content).to eq([])
  end

  it "keeps a snapshot of the content" do
    content = nil
    drawing do |frame|
      frame.set_cell(0, 0, Ratatui::Cell.new("a"))
      content = frame.content
      frame.set_cell(0, 0, Ratatui::Cell.new("b"))
    end
    expect(content.first.symbol).to eq("a")
    expect(terminal.cell(0, 0).symbol).to eq("b")
  end

  it "clears the cell after a wide character" do
    drawing do |frame|
      frame.set_cell(1, 0, Ratatui::Cell.new("x"))
      frame.set_string(0, 0, "가")
    end
    expect(terminal.cell(0, 0).symbol).to eq("가")
    expect(terminal.cell(1, 0).symbol).to eq(" ")
  end

  it "writes a string that ends at the last column" do
    drawing { |frame| frame.set_string(4, 0, "ab") }
    expect(terminal.line(0)).to eq("    ab")
  end

  it "keeps the style of the cells around a written string" do
    drawing do |frame|
      frame.set_string(0, 0, "ab", Ratatui::Style.new.fg(:red))
      frame.set_string(2, 0, "cd", Ratatui::Style.new.fg(:green))
    end
    expect(terminal.cell(0, 0).style.fg).to eq(Ratatui::Color.named(:red))
    expect(terminal.cell(2, 0).style.fg).to eq(Ratatui::Color.named(:green))
  end

  it "keeps a multi byte symbol through the content" do
    content = nil
    drawing do |frame|
      frame.set_cell(0, 0, Ratatui::Cell.new("☘"))
      content = frame.content
    end
    expect(content.first.symbol).to eq("☘")
  end

  it "counts the cells that come back" do
    content = nil
    drawing { |frame| content = frame.content }
    expect(content.length).to eq(12)
  end
end
