# frozen_string_literal: true

require "spec_helper"

RSpec.describe Ratatui::Span do
  it "wraps raw content" do
    span = described_class.raw("hello")
    expect(span.content).to eq("hello")
    expect(span.width).to eq(5)
  end

  it "carries a style" do
    span = described_class.styled("hi", Ratatui::Style.new.fg(:red))
    expect(span.style.fg).to eq(Ratatui::Color.named(:red))
  end

  it "sets a style" do
    span = described_class.raw("hi").set_style(Ratatui::Style.new.add_modifier(:bold))
    expect(span.style.has_modifier?(:bold)).to be(true)
  end

  it "renders to a string" do
    expect(described_class.raw("hi").to_s).to eq("hi")
  end

  it "converts to an aligned line" do
    expect(described_class.raw("hi").centered).to be_a(Ratatui::Line)
  end

  it "compares by value" do
    expect(described_class.raw("hi")).to eq(described_class.raw("hi"))
    expect(described_class.raw("hi")).not_to eq(described_class.raw("bye"))
  end
end

RSpec.describe Ratatui::Line do
  it "builds from spans" do
    line = described_class.new([Ratatui::Span.raw("a"), Ratatui::Span.raw("bc")])
    expect(line.spans.map(&:content)).to eq(["a", "bc"])
    expect(line.width).to eq(3)
  end

  it "builds from raw content" do
    expect(described_class.raw("hello").to_s).to eq("hello")
  end

  it "sets and reads alignment" do
    expect(described_class.raw("x").set_alignment(:center).alignment).to eq(:center)
    expect(described_class.raw("x").centered.alignment).to eq(:center)
    expect(described_class.raw("x").alignment).to be_nil
  end

  it "pushes a span" do
    line = described_class.raw("a").push_span(Ratatui::Span.raw("b"))
    expect(line.to_s).to eq("ab")
  end

  it "compares by value" do
    expect(described_class.raw("hi")).to eq(described_class.raw("hi"))
  end
end

RSpec.describe Ratatui::Text do
  it "builds from lines" do
    text = described_class.new([Ratatui::Line.raw("one"), Ratatui::Line.raw("two")])
    expect(text.lines.map(&:to_s)).to eq(["one", "two"])
  end

  it "builds from raw multi-line content" do
    text = described_class.raw("a\nb")
    expect(text.lines.length).to eq(2)
  end

  it "sets a style and alignment" do
    text = described_class.raw("x").set_style(Ratatui::Style.new.fg(:blue)).set_alignment(:right)
    expect(text.style.fg).to eq(Ratatui::Color.named(:blue))
    expect(text.alignment).to eq(:right)
  end

  it "pushes a line" do
    text = described_class.raw("a").push_line(Ratatui::Line.raw("b"))
    expect(text.lines.length).to eq(2)
  end
end
