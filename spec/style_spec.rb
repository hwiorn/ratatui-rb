# frozen_string_literal: true

require "spec_helper"

RSpec.describe Ratatui::Color do
  it "builds an rgb color" do
    expect(described_class.rgb(255, 0, 0).to_s).to eq("#FF0000")
  end

  it "builds an indexed color" do
    expect(described_class.indexed(5).to_s).to eq("5")
  end

  it "builds a color from a packed u32" do
    expect(described_class.from_u32(0xFFAA00)).to eq(described_class.rgb(255, 170, 0))
  end

  it "builds a named color from a symbol" do
    expect(described_class.named(:light_blue).to_s).to eq("LightBlue")
    expect(described_class.named(:reset).to_s).to eq("Reset")
  end

  it "parses names and hex strings" do
    expect(described_class.parse("#00ff00")).to eq(described_class.rgb(0, 255, 0))
    expect(described_class.parse("red")).to eq(described_class.named(:red))
  end

  it "converts from HSL (palette feature)" do
    expect(described_class.from_hsl(0.0, 1.0, 0.5).to_s).to match(/\A#[0-9A-F]{6}\z/)
  end

  it "converts from HSLuv (palette feature)" do
    expect(described_class.from_hsluv(0.0, 100.0, 50.0).to_s).to match(/\A#[0-9A-F]{6}\z/)
  end

  it "compares by value and is hashable" do
    expect(described_class.rgb(1, 2, 3)).to eq(described_class.rgb(1, 2, 3))
    expect(described_class.rgb(1, 2, 3)).not_to eq(described_class.rgb(3, 2, 1))
    expect(described_class.rgb(1, 2, 3).hash).to eq(described_class.rgb(1, 2, 3).hash)
  end

  it "raises on an unknown name" do
    expect { described_class.named(:chartreuse) }.to raise_error(ArgumentError, /color/)
    expect { described_class.parse("not-a-color") }.to raise_error(ArgumentError, /color/)
  end
end

RSpec.describe Ratatui::Style do
  let(:color) { Ratatui::Color }

  it "starts empty" do
    style = described_class.new
    expect(style.fg).to be_nil
    expect(style.bg).to be_nil
    expect(style.underline_color).to be_nil
  end

  it "sets foreground and background, coercing symbols and colors" do
    style = described_class.new.fg(:red).bg(color.rgb(0, 0, 0))
    expect(style.fg).to eq(color.named(:red))
    expect(style.bg).to eq(color.rgb(0, 0, 0))
  end

  it "sets the underline color" do
    expect(described_class.new.underline_color(:blue).underline_color).to eq(color.named(:blue))
  end

  it "accepts a hex string as a color" do
    expect(described_class.new.fg("#ABCDEF").fg).to eq(color.rgb(0xAB, 0xCD, 0xEF))
  end

  it "adds modifiers from a symbol array" do
    style = described_class.new.add_modifier([:bold, :italic])
    expect(style.has_modifier?(:bold)).to be(true)
    expect(style.has_modifier?(:italic)).to be(true)
    expect(style.has_modifier?([:bold, :italic])).to be(true)
    expect(style.has_modifier?(:underlined)).to be(false)
  end

  it "accepts a lone modifier symbol" do
    expect(described_class.new.add_modifier(:bold).has_modifier?(:bold)).to be(true)
  end

  it "removes modifiers" do
    style = described_class.new.add_modifier([:bold, :italic]).remove_modifier([:italic])
    expect(style.has_modifier?(:bold)).to be(true)
    expect(style.has_modifier?(:italic)).to be(false)
  end

  it "patches one style over another" do
    patched = described_class.new.fg(:red).patch(described_class.new.bg(:blue))
    expect(patched.fg).to eq(color.named(:red))
    expect(patched.bg).to eq(color.named(:blue))
  end

  it "produces a reset style" do
    expect(described_class.reset.fg).to eq(color.named(:reset))
  end

  it "compares by value and is hashable" do
    expect(described_class.new.fg(:red)).to eq(described_class.new.fg(:red))
    expect(described_class.new.fg(:red)).not_to eq(described_class.new.fg(:blue))
    expect(described_class.new.fg(:red).hash).to eq(described_class.new.fg(:red).hash)
  end

  it "raises on an unknown modifier symbol" do
    expect { described_class.new.add_modifier([:sparkle]) }.to raise_error(ArgumentError, /modifier/)
  end
end
