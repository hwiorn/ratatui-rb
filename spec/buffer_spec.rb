# frozen_string_literal: true

require "spec_helper"

RSpec.describe Ratatui::Cell do
  it "carries a symbol" do
    expect(described_class.new("x").symbol).to eq("x")
  end

  it "defaults to a space symbol" do
    expect(described_class.new(" ").symbol).to eq(" ")
  end

  it "builds foreground and background via set_* methods" do
    cell = described_class.new("a").set_fg(:red).set_bg("#000000")
    expect(cell.style.fg).to eq(Ratatui::Color.named(:red))
    expect(cell.style.bg).to eq(Ratatui::Color.rgb(0, 0, 0))
  end

  it "applies a full style" do
    cell = described_class.new("b").set_style(Ratatui::Style.new.fg(:blue).add_modifier(:bold))
    expect(cell.style.fg).to eq(Ratatui::Color.named(:blue))
    expect(cell.style.has_modifier?(:bold)).to be(true)
  end
end

RSpec.describe Ratatui::Buffer do
  let(:area) { Ratatui::Rect.new(0, 0, 5, 2) }

  it "is created empty over an area" do
    buffer = described_class.empty(area)
    expect(buffer.area).to eq(area)
    expect(buffer.content.length).to eq(10)
    expect(buffer.cell(0, 0).symbol).to eq(" ")
  end

  it "is created filled with a cell" do
    buffer = described_class.filled(Ratatui::Rect.new(0, 0, 2, 1), Ratatui::Cell.new("z"))
    expect(buffer.cell(0, 0).symbol).to eq("z")
    expect(buffer.cell(1, 0).symbol).to eq("z")
  end

  it "writes a styled string" do
    buffer = described_class.empty(area)
    buffer.set_string(0, 0, "hi", Ratatui::Style.new.fg(:red))
    expect(buffer.cell(0, 0).symbol).to eq("h")
    expect(buffer.cell(1, 0).symbol).to eq("i")
    expect(buffer.cell(0, 0).style.fg).to eq(Ratatui::Color.named(:red))
  end

  it "returns nil for an out-of-bounds cell" do
    expect(described_class.empty(area).cell(99, 99)).to be_nil
  end

  it "sets a style over an area" do
    buffer = described_class.empty(area)
    buffer.set_style(area, Ratatui::Style.new.bg(:blue))
    expect(buffer.cell(0, 0).style.bg).to eq(Ratatui::Color.named(:blue))
    expect(buffer.cell(4, 1).style.bg).to eq(Ratatui::Color.named(:blue))
  end

  it "sets an individual cell" do
    buffer = described_class.empty(area)
    buffer.set_cell(2, 1, Ratatui::Cell.new("Q"))
    expect(buffer.cell(2, 1).symbol).to eq("Q")
  end

  it "resets to blank" do
    buffer = described_class.empty(area)
    buffer.set_string(0, 0, "hi", Ratatui::Style.new.fg(:red))
    buffer.reset
    expect(buffer.cell(0, 0).symbol).to eq(" ")
  end
end
