# frozen_string_literal: true

require "spec_helper"

RSpec.describe "Typed rendering" do
  it "returns independent rows preserving origins, symbols and spaces" do
    buffer = Ratatui::Buffer.empty(Ratatui::Rect.new(4, 2, 3, 2))
    buffer.set_string(4, 2, "é!", Ratatui::Style.new)
    rows = buffer.lines
    buffer.reset
    expect(rows).to eq(["é! ", "   "])
    expect(buffer.lines).to eq(["   ", "   "])
  end

  it "preserves row count for empty dimensions" do
    expect(Ratatui::Buffer.empty(Ratatui::Rect.new(0, 0, 0, 2)).lines).to eq(["", ""])
    expect(Ratatui::Buffer.empty(Ratatui::Rect.new(0, 0, 3, 0)).lines).to eq([])
  end

  it "ships typed frame methods and the snapshot API" do
    spec = Gem::Specification.load("ratatui-rb.gemspec")
    expect(spec.files).to include("sig/ratatui.rbs")
    sig = File.read("sig/ratatui.rbs")
    expect(sig).to include("def lines: () -> Array[String]")
    expect(sig).not_to match(/def render.*untyped/)
    expect(sig).to include("Widgets::ListState", "Widgets::TableState", "Widgets::ScrollbarState")
  end
end
