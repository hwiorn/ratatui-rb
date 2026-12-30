# frozen_string_literal: true

require "spec_helper"

# REQ-EXT-1, REQ-EXT-2, REQ-EXT-3: the frame seam lets an extension gem draw
# cells and strings into a frame and read the frame content back.
RSpec.describe "Ratatui::Frame writes" do
  let(:terminal) { Ratatui::Terminal.test(6, 2) }
  let(:red) { Ratatui::Color.named(:red) }
  let(:red_text) { Ratatui::Style.new.fg(:red) }

  def drawing
    terminal.draw { |frame| yield frame }
  end

  it "writes a cell into the frame" do
    drawing { |frame| frame.set_cell(1, 0, Ratatui::Cell.new("#")) }
    expect(terminal.cell(1, 0).symbol).to eq("#")
  end

  it "keeps the other cells when one cell is written" do
    drawing do |frame|
      frame.render_widget(Ratatui::Widgets::Paragraph.new("abc"), frame.area)
      frame.set_cell(1, 0, Ratatui::Cell.new("#"))
    end
    expect(terminal.line(0)).to eq("a#c   ")
  end

  it "writes the style of the cell" do
    drawing { |frame| frame.set_cell(0, 0, Ratatui::Cell.new("x").set_fg(red)) }
    expect(terminal.cell(0, 0).style.fg).to eq(red)
  end

  it "raises outside the frame area" do
    expect { drawing { |frame| frame.set_cell(9, 9, Ratatui::Cell.new("x")) } }
      .to raise_error(ArgumentError)
  end

  it "raises when the value is not a cell" do
    expect { drawing { |frame| frame.set_cell(0, 0, "x") } }
      .to raise_error(TypeError)
  end

  it "writes a string into the frame" do
    drawing { |frame| frame.set_string(1, 0, "hey", red_text) }
    expect(terminal.cell(2, 0).symbol).to eq("e")
    expect(terminal.cell(2, 0).style.fg).to eq(red)
  end

  it "writes a string without a style" do
    drawing { |frame| frame.set_string(0, 0, "hi") }
    expect(terminal.line(0)).to start_with("hi")
  end

  it "raises when the string starts outside the frame area" do
    expect { drawing { |frame| frame.set_string(9, 0, "x") } }
      .to raise_error(ArgumentError)
  end

  it "reads the frame content in row order" do
    content = nil
    drawing do |frame|
      frame.render_widget(Ratatui::Widgets::Paragraph.new("ab"), frame.area)
      content = frame.content
    end
    expect(content.length).to eq(12)
    expect(content.map(&:symbol).join).to eq("ab    " + "      ")
  end

  it "sees a later write in a later read" do
    seen = nil
    drawing do |frame|
      frame.set_cell(0, 0, Ratatui::Cell.new("z"))
      seen = frame.content.first.symbol
    end
    expect(seen).to eq("z")
  end
end
