# frozen_string_literal: true

require "spec_helper"

RSpec.describe "Ratatui geometry types" do
  describe Ratatui::Position do
    subject(:position) { described_class.new(3, 7) }

    it "exposes its coordinates" do
      expect(position.x).to eq(3)
      expect(position.y).to eq(7)
    end

    it "compares by value" do
      expect(position).to eq(described_class.new(3, 7))
      expect(position).not_to eq(described_class.new(7, 3))
      expect(position).not_to eq("not a position")
    end

    it "is usable as a hash key" do
      expect(described_class.new(3, 7).hash).to eq(position.hash)
      table = { position => :found }
      expect(table[described_class.new(3, 7)]).to eq(:found)
    end

    it "renders a human-readable string" do
      expect(position.to_s).to eq("(3, 7)")
    end
  end

  describe Ratatui::Size do
    subject(:size) { described_class.new(10, 4) }

    it "exposes width and height" do
      expect(size.width).to eq(10)
      expect(size.height).to eq(4)
    end

    it "computes area" do
      expect(size.area).to eq(40)
    end

    it "compares by value" do
      expect(size).to eq(described_class.new(10, 4))
      expect(size).not_to eq(described_class.new(4, 10))
    end
  end

  describe Ratatui::Margin do
    subject(:margin) { described_class.new(2, 1) }

    it "exposes horizontal and vertical" do
      expect(margin.horizontal).to eq(2)
      expect(margin.vertical).to eq(1)
    end

    it "compares by value" do
      expect(margin).to eq(described_class.new(2, 1))
    end
  end

  describe Ratatui::Rect do
    subject(:rect) { described_class.new(2, 3, 20, 10) }

    it "exposes position and dimensions" do
      expect([rect.x, rect.y, rect.width, rect.height]).to eq([2, 3, 20, 10])
    end

    it "computes edges" do
      expect(rect.left).to eq(2)
      expect(rect.top).to eq(3)
      expect(rect.right).to eq(22)
      expect(rect.bottom).to eq(13)
    end

    it "computes area and emptiness" do
      expect(rect.area).to eq(200)
      expect(rect).not_to be_empty
      expect(described_class.new(0, 0, 0, 5)).to be_empty
    end

    it "provides a zero rect" do
      expect(described_class.zero).to eq(described_class.new(0, 0, 0, 0))
    end

    it "shrinks by an inner margin" do
      inner = rect.inner(Ratatui::Margin.new(2, 1))
      expect(inner).to eq(described_class.new(4, 4, 16, 8))
    end

    it "converts to size and position" do
      expect(rect.as_size).to eq(Ratatui::Size.new(20, 10))
      expect(rect.as_position).to eq(Ratatui::Position.new(2, 3))
    end

    it "computes intersection and intersects?" do
      other = described_class.new(10, 3, 20, 10)
      expect(rect.intersects?(other)).to be(true)
      expect(rect.intersection(other)).to eq(described_class.new(10, 3, 12, 10))
      expect(rect.intersects?(described_class.new(100, 100, 1, 1))).to be(false)
    end

    it "computes union" do
      other = described_class.new(2, 3, 5, 30)
      expect(rect.union(other)).to eq(described_class.new(2, 3, 20, 30))
    end

    it "tests point containment" do
      expect(rect.contains?(Ratatui::Position.new(2, 3))).to be(true)
      expect(rect.contains?(Ratatui::Position.new(22, 13))).to be(false)
    end

    it "compares by value and is hashable" do
      expect(rect).to eq(described_class.new(2, 3, 20, 10))
      expect(rect.hash).to eq(described_class.new(2, 3, 20, 10).hash)
    end

    it "renders a human-readable string" do
      expect(rect.to_s).to eq("20x10+2+3")
    end
  end
end
