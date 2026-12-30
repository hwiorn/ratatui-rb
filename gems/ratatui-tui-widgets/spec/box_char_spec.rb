# frozen_string_literal: true

require "spec_helper"

RSpec.describe Ratatui::Widgets::BoxChar do
  let(:area) { Ratatui::Rect.new(0, 0, 4, 3) }

  it "draws the art of a letter" do
    buffer = Ratatui::Buffer.empty(area)
    described_class.new("A").render(buffer, area)
    expect(buffer.cell(0, 0).symbol).to eq("╭")
    expect(buffer.cell(1, 0).symbol).to eq("─")
    expect(buffer.cell(2, 0).symbol).to eq("╮")
    expect(buffer.cell(0, 1).symbol).to eq("├")
  end

  it "draws a lower case letter as an upper case one" do
    buffer = Ratatui::Buffer.empty(area)
    described_class.new("a").render(buffer, area)
    expect(buffer.cell(0, 0).symbol).to eq("╭")
    expect(buffer.cell(0, 2).symbol).to eq("╵")
  end

  it "draws a space for a character it does not know" do
    buffer = Ratatui::Buffer.empty(area)
    described_class.new("é").render(buffer, area)
    expect(buffer.cell(0, 0).symbol).to eq(" ")
  end

  it "keeps the art inside the area" do
    buffer = Ratatui::Buffer.empty(Ratatui::Rect.new(0, 0, 3, 2))
    small = Ratatui::Rect.new(0, 0, 2, 1)
    described_class.new("A").render(buffer, small)
    expect(buffer.cell(0, 0).symbol).to eq("╭")
    expect(buffer.cell(1, 0).symbol).to eq("─")
    expect(buffer.cell(2, 0).symbol).to eq(" ")
    expect(buffer.cell(0, 1).symbol).to eq(" ")
  end

  it "draws the art of a digit" do
    buffer = Ratatui::Buffer.empty(area)
    described_class.new("0").render(buffer, area)
    expect(buffer.cell(1, 1).symbol).to eq("╱")
  end
end

# The third review of the extension gems found the keys of the table.
RSpec.describe "Ratatui::Widgets::BoxChar keys" do
  it "draws the art of a quote" do
    buffer = Ratatui::Buffer.empty(Ratatui::Rect.new(0, 0, 4, 3))
    Ratatui::Widgets::BoxChar.new("\x27").render(buffer, Ratatui::Rect.new(0, 0, 4, 3))
    expect(buffer.cell(0, 0).symbol).to eq("╭")
  end

  it "draws the art of a backslash" do
    buffer = Ratatui::Buffer.empty(Ratatui::Rect.new(0, 0, 4, 4))
    Ratatui::Widgets::BoxChar.new("\\\\").render(buffer, Ratatui::Rect.new(0, 0, 4, 4))
    expect(buffer.cell(0, 1).symbol).to eq("╲")
  end
end
