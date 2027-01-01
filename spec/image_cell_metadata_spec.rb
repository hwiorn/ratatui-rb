# frozen_string_literal: true
require "spec_helper"

RSpec.describe "Image cell metadata" do
  it "preserves immutable style and symbol when changing diff behavior" do
    cell = Ratatui::Cell.new("x").set_fg(:red)
    changed = cell.with_diff_option("width", 1)
    expect(changed.diff_option).to eq("width")
    expect(changed.diff_width).to eq(1)
    expect(changed.symbol).to eq("x")
    expect(changed.style.fg).to eq(cell.style.fg)
    expect(cell.diff_option).to eq("none")
  end

  it "roundtrips skip and always through a real Frame" do
    terminal = Ratatui::Terminal.test(2, 1)
    terminal.draw do |frame|
      %w[skip always].each_with_index do |name, x|
        frame.set_cell(x, 0, Ratatui::Cell.new("x").with_diff_option(name, 0))
        expect(frame.cell(x, 0).diff_option).to eq(name)
      end
    end
  end

  it "rejects invalid options and forced widths" do
    cell = Ratatui::Cell.new("x")
    expect { cell.with_diff_option("other", 0) }.to raise_error(ArgumentError)
    expect { cell.with_diff_option("width", 0) }.to raise_error(ArgumentError)
    expect { cell.with_diff_option("width", -1) }.to raise_error(ArgumentError)
    expect { cell.with_diff_option("width", 65536) }.to raise_error(ArgumentError)
  end
  it "rejects forced width beyond the row before modifying Buffer or Frame" do
    cell = Ratatui::Cell.new("x").with_diff_option("width", 2)
    buffer = Ratatui::Buffer.filled(Ratatui::Rect.new(3, 4, 3, 2), Ratatui::Cell.new("#"))
    expect { buffer.set_cell(5, 4, cell) }.to raise_error(ArgumentError)
    expect(buffer.lines).to eq(["###", "###"])
    buffer.set_cell(4, 4, cell)
    expect(buffer.cell(4, 4).diff_width).to eq(2)
    terminal = Ratatui::Terminal.test(3, 2)
    terminal.draw do |frame|
      expect { frame.set_cell(2, 0, cell) }.to raise_error(ArgumentError)
      frame.set_cell(1, 0, cell)
      expect(frame.cell(1, 0).diff_width).to eq(2)
      frame.set_cell(0, 1, Ratatui::Cell.new("z").with_diff_option("none", 0))
      expect(frame.cell(0, 1).diff_option).to eq("none")
    end
    expect(terminal.line(1)).to start_with("z")
  end
  it "checks forced width on filled buffers including the last column" do
    wide = Ratatui::Cell.new("x").with_diff_option("width", 2)
    expect { Ratatui::Buffer.filled(Ratatui::Rect.new(0, 0, 1, 1), wide) }.to raise_error(ArgumentError)
    expect { Ratatui::Buffer.filled(Ratatui::Rect.new(3, 4, 4, 2), wide) }.to raise_error(ArgumentError)
    unit = Ratatui::Cell.new("x").with_diff_option("width", 1)
    expect(Ratatui::Buffer.filled(Ratatui::Rect.new(3, 4, 2, 1), unit).lines).to eq(["xx"])
    expect(Ratatui::Buffer.filled(Ratatui::Rect.new(0, 0, 0, 0), wide).content).to eq([])
  end
  # allium: default/resize-width
  it "rejects a resize that makes retained forced-width cells cross a row atomically" do
    buffer = Ratatui::Buffer.empty(Ratatui::Rect.new(0, 0, 3, 1))
    buffer.set_cell(1, 0, Ratatui::Cell.new("x").with_diff_option("width", 2))
    expect { buffer.resize(Ratatui::Rect.new(0, 0, 2, 1)) }.to raise_error(ArgumentError)
    expect(buffer.area.width).to eq(3)
    expect(buffer.cell(1, 0).diff_width).to eq(2)
    buffer.resize(Ratatui::Rect.new(0, 0, 4, 1))
    expect(buffer.area.width).to eq(4)
  end

end
