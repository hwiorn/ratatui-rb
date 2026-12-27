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
  # allium:intact-graphemes
  it "keeps graphemes intact across styled span boundaries" do
    red = Ratatui::Style.new.fg(:red)
    ["é", "한", "🇰🇷", "👩‍💻", "👩🏾‍💻", "🏳️‍🌈", "क्ष", "ন্ব"].each do |cluster|
      parts = cluster.chars
      first = Ratatui::Span.styled(parts.shift, red)
      spans = [first, *parts.map { |part| Ratatui::Span.raw(part) }, Ratatui::Span.raw("字")]
      [described_class.new(spans), spans.drop(1).reduce(described_class.new([first]), :push_span)].each do |line|
        expect(line.to_s).to eq(cluster + "字")
        expect(line.width).to eq(described_class.raw(cluster + "字").width)
        expect(line.spans.first.content).to eq(cluster)
        expect(line.spans.first.style.fg).to eq(red.fg)
        expect(line.spans.last.content).to eq("字")
      end
    end
  end

  it "moves only continuations across empty spans, keeping suffix styles and original values" do
    blue = Ratatui::Style.new.fg(:blue)
    [
      ["a\r", "\nb", "a\r\n", "b"],
      ["e", "́z", "é", "z"],
      ["🇰", "🇷🇺🇸", "🇰🇷", "🇺🇸"],
      ["🇰🇷", "🇺🇸", "🇰🇷", "🇺🇸"],
      ["👩‍", "💻字", "👩‍💻", "字"],
      ["क्", "षक", "क्ष", "क"]
    ].each do |left, right, head, tail|
      suffix = Ratatui::Span.styled(right, blue)
      prefix = described_class.new([left, ""])
      [described_class.new([left, "", suffix]), prefix.push_span(suffix)].each do |line|
        expect(line.spans.map(&:content)).to eq([head, "", tail])
        expect(line.spans.last.style.fg).to eq(blue.fg)
      end
      expect(prefix.spans.map(&:content)).to eq([left, ""])
      expect(suffix.content).to eq(right)
    end
  end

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

RSpec.describe "native text storage" do
  # allium:text-memory-accounting
  it "includes owned strings and nested spans in Ruby memory reports", skip: RUBY_ENGINE != "ruby" do
    require "objspace"
    body = "한é👩‍💻" * 16_384
    values = [Ratatui::Span.raw(body), Ratatui::Line.new([body, body]), Ratatui::Text.raw("#{body}\n#{body}")]
    values.zip([1, 2, 2]).each do |value, copies|
      expect(ObjectSpace.memsize_of(value)).to be >= body.bytesize * copies
    end
  end

  # allium:text-measurements
  it "keeps an appended cluster together without changing a measured Text" do
    text = Ratatui::Text.raw("a\n👩")
    3.times { expect(text.width).to eq(2) }
    longer = text.push_span(Ratatui::Span.raw("‍💻字"))
    3.times { expect(longer.width).to eq(4) }
    expect(longer.lines.last.spans.map(&:content)).to eq(["👩‍💻", "字"])
    expect(text.lines.last.to_s).to eq("👩")
    expect(text.width).to eq(2)
    expect(longer.push_line(Ratatui::Line.raw("abcde")).width).to eq(5)
  end
end
