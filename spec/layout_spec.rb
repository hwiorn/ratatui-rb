# frozen_string_literal: true

require "spec_helper"

RSpec.describe Ratatui::Constraint do
  it "builds each constraint kind" do
    expect(described_class.length(3).to_s).to eq("Length(3)")
    expect(described_class.min(0).to_s).to eq("Min(0)")
    expect(described_class.max(8).to_s).to eq("Max(8)")
    expect(described_class.percentage(50).to_s).to eq("Percentage(50)")
    expect(described_class.ratio(1, 3).to_s).to eq("Ratio(1, 3)")
    expect(described_class.fill(2).to_s).to eq("Fill(2)")
  end

  it "compares by value and is hashable" do
    expect(described_class.length(3)).to eq(described_class.length(3))
    expect(described_class.length(3)).not_to eq(described_class.length(4))
    expect(described_class.length(3)).not_to eq("nope")
    expect(described_class.length(3).hash).to eq(described_class.length(3).hash)
  end
end

RSpec.describe Ratatui::Layout do
  let(:c) { Ratatui::Constraint }

  it "splits vertically by constraints" do
    rects = described_class.vertical([c.length(3), c.min(0)]).split(Ratatui::Rect.new(0, 0, 10, 10))
    expect(rects.length).to eq(2)
    expect(rects[0]).to eq(Ratatui::Rect.new(0, 0, 10, 3))
    expect(rects[1]).to eq(Ratatui::Rect.new(0, 3, 10, 7))
  end

  it "splits horizontally by constraints" do
    rects = described_class.horizontal([c.percentage(50), c.percentage(50)]).split(Ratatui::Rect.new(0, 0, 10, 4))
    expect(rects.map(&:width)).to eq([5, 5])
    expect(rects.map(&:x)).to eq([0, 5])
  end

  it "accepts an explicit direction symbol" do
    layout = described_class.new(:vertical, [c.min(0)])
    rect = layout.direction(:horizontal).split(Ratatui::Rect.new(0, 0, 10, 4)).first
    expect(rect).to eq(Ratatui::Rect.new(0, 0, 10, 4))
  end

  it "applies an outer margin" do
    rect = described_class.vertical([c.min(0)]).margin(1).split(Ratatui::Rect.new(0, 0, 10, 10)).first
    expect(rect).to eq(Ratatui::Rect.new(1, 1, 8, 8))
  end

  it "honours a flex mode" do
    rects = described_class.horizontal([c.length(2), c.length(2)])
                           .flex(:center)
                           .split(Ratatui::Rect.new(0, 0, 10, 1))
    expect(rects.map(&:width)).to eq([2, 2])
    expect(rects.first.x).to be > 0
  end

  it "inserts spacing between segments" do
    rects = described_class.horizontal([c.length(2), c.length(2)])
                           .spacing(2)
                           .split(Ratatui::Rect.new(0, 0, 10, 1))
    gap = rects[1].x - (rects[0].x + rects[0].width)
    expect(gap).to be >= 2
  end

  it "rejects an unknown direction symbol" do
    expect { described_class.new(:diagonal, [c.min(0)]) }.to raise_error(ArgumentError, /direction/)
  end

  it "rejects an unknown flex symbol" do
    expect { described_class.vertical([c.min(0)]).flex(:bogus) }.to raise_error(ArgumentError, /flex/)
  end
end
