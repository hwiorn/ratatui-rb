# frozen_string_literal: true

require "spec_helper"

RSpec.describe "fixed lengths" do
  let(:area) { Ratatui::Rect.new(0, 0, 32, 10) }
  let(:layout) { Ratatui::Layout }
  let(:table) { Ratatui::Widgets::Table }
  let(:sizes) { [3, Ratatui::Constraint.fill(1), 2] }
  let(:wrapped) { [Ratatui::Constraint.length(3), sizes[1], Ratatui::Constraint.length(2)] }

  it "mixes integer lengths and flexible constraints in both directions" do
    %i[horizontal vertical].each do |direction|
      expected = layout.new(direction, wrapped).split(area)
      expect(layout.new(direction, sizes).split(area)).to eq(expected)
      expect(layout.public_send(direction, sizes).split(area)).to eq(expected)
      expect(layout.new(direction, []).constraints(sizes).split(area)).to eq(expected)
    end
  end

  it "renders identical table columns" do
    outputs = [wrapped, sizes].map do |widths|
      buffer = Ratatui::Buffer.empty(area)
      table.new([%w[abc def gh]], widths).render(area, buffer)
      buffer.lines
    end
    expect(outputs.first).to include(a_string_including("abc", "def", "gh"))
    expect(outputs.last).to eq(outputs.first)
  end

  it "uses the same unsigned length bounds and rejects non-integers" do
    [->(v) { layout.vertical([v]) }, ->(v) { table.new([], [v]) }].each do |build|
      [0, 65_535].each { |n| expect { build.call(n) }.not_to raise_error }
      [-1, 65_536].each { |n| expect { build.call(n) }.to raise_error(RangeError) }
      [nil, 2.5, "2"].each { |v| expect { build.call(v) }.to raise_error(TypeError) }
    end
  end
end
