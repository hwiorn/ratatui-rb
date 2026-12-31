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
end
