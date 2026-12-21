# frozen_string_literal: true

require "spec_helper"
require "objspace"

RSpec.describe "element arrays" do
  it "reserves known result lengths without excess growth" do
    line = Ratatui::Line.new([Ratatui::Span.raw("가")] * 1000)
    text = Ratatui::Text.new([Ratatui::Line.raw("가")] * 1000)
    buffer = Ratatui::Buffer.empty(Ratatui::Rect.new(0, 0, 100, 10))
    [line.spans, text.lines, buffer.content].each do |array|
      expect(array.length).to eq(1000)
      expect(ObjectSpace.memsize_of(array)).to be <= ObjectSpace.memsize_of(Array.new(1000))
    end
  end

  it "keeps order across batch boundaries and returns fresh arrays" do
    values = Array.new(257) { |i| "가#{i}" }
    line = Ratatui::Line.new(values.map { |s| Ratatui::Span.raw(s) })
    text = Ratatui::Text.new(values.map { |s| Ratatui::Line.raw(s) })
    line.spans.clear
    GC.start
    expect(line.spans.map(&:to_s)).to eq(values)
    expect(text.lines.map(&:to_s)).to eq(values)
    expect(Ratatui::Line.new([]).spans).to be_empty
    expect(Ratatui::Text.new([]).lines).to be_empty
  end
end
