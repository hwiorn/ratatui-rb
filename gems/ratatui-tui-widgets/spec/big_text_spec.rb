# frozen_string_literal: true

require "spec_helper"

RSpec.describe Ratatui::Widgets::BigText do
  let(:area) { Ratatui::Rect.new(0, 0, 8, 8) }

  it "draws the glyph of a letter in the cells" do
    buffer = Ratatui::Buffer.empty(area)
    described_class.new("A").render(buffer, area)
    # The first row of the glyph of A sets the third and the fourth pixel.
    expect(buffer.cell(0, 0).symbol).to eq(" ")
    expect(buffer.cell(2, 0).symbol).to eq("█")
    expect(buffer.cell(3, 0).symbol).to eq("█")
    expect(buffer.cell(4, 0).symbol).to eq(" ")
  end

  it "draws eight rows of a letter" do
    buffer = Ratatui::Buffer.empty(area)
    described_class.new("A").render(buffer, area)
    expect(buffer.cell(1, 1).symbol).to eq("█")
    expect(buffer.cell(0, 7).symbol).to eq(" ")
  end

  it "takes eight cells per letter" do
    buffer = Ratatui::Buffer.empty(Ratatui::Rect.new(0, 0, 16, 8))
    described_class.new("AB").render(buffer, Ratatui::Rect.new(0, 0, 16, 8))
    alone = Ratatui::Buffer.empty(Ratatui::Rect.new(0, 0, 8, 8))
    described_class.new("B").render(alone, Ratatui::Rect.new(0, 0, 8, 8))
    expect(buffer.cell(8, 0).symbol).to eq(alone.cell(0, 0).symbol)
    expect(buffer.cell(15, 7).symbol).to eq(alone.cell(7, 7).symbol)
  end

  it "styles the cells of the text" do
    buffer = Ratatui::Buffer.empty(area)
    described_class.new("A", style: Ratatui::Style.new.fg(:red)).render(buffer, area)
    expect(buffer.cell(2, 0).style.fg).to eq(Ratatui::Color.named(:red))
  end

  it "draws nothing for a character no font has" do
    buffer = Ratatui::Buffer.empty(area)
    described_class.new("\u{10FFFD}").render(buffer, area)
    expect(buffer.cell(0, 0).symbol).to eq(" ")
  end

  it "centers the text in the area" do
    buffer = Ratatui::Buffer.empty(Ratatui::Rect.new(0, 0, 20, 8))
    described_class.new("A", alignment: :center).render(buffer, Ratatui::Rect.new(0, 0, 20, 8))
    expect(buffer.cell(6, 0).symbol).to eq(" ")
    expect(buffer.cell(8, 0).symbol).to eq("█")
  end

  it "puts the text at the right of the area" do
    buffer = Ratatui::Buffer.empty(Ratatui::Rect.new(0, 0, 20, 8))
    described_class.new("A", alignment: :right).render(buffer, Ratatui::Rect.new(0, 0, 20, 8))
    expect(buffer.cell(12, 0).symbol).to eq(" ")
    expect(buffer.cell(14, 0).symbol).to eq("█")
  end

  it "draws a letter with half height pixels" do
    buffer = Ratatui::Buffer.empty(Ratatui::Rect.new(0, 0, 8, 4))
    described_class.new("A", pixel_size: :half_height).render(buffer, Ratatui::Rect.new(0, 0, 8, 4))
    # The second pixel row of A is empty under the fourth column.
    expect(buffer.cell(2, 0).symbol).to eq("█")
    expect(buffer.cell(4, 0).symbol).to eq("▄")
  end

  it "raises for an unknown pixel size" do
    expect { described_class.new("A", pixel_size: :tiny).render(Ratatui::Buffer.empty(area), area) }
      .to raise_error(ArgumentError)
  end
end

# The review of the extension gems found the edges of the big text.
RSpec.describe "Ratatui::Widgets::BigText edges" do
  it "keeps the letters inside the area" do
    buffer = Ratatui::Buffer.empty(Ratatui::Rect.new(0, 0, 4, 8))
    Ratatui::Widgets::BigText.new("A").render(buffer, Ratatui::Rect.new(0, 0, 4, 8))
    # The first row of the glyph sets the third and the fourth pixel.
    expect(buffer.cell(2, 0).symbol).to eq("█")
    expect(buffer.cell(3, 0).symbol).to eq("█")
    expect(buffer.cell(4, 0)).to be_nil
  end

  it "keeps the text inside the area when it is centered" do
    buffer = Ratatui::Buffer.empty(Ratatui::Rect.new(0, 0, 4, 8))
    Ratatui::Widgets::BigText.new("AB", alignment: :center).render(buffer, Ratatui::Rect.new(0, 0, 4, 8))
    expect(buffer.cell(0, 0).symbol).to eq(" ")
  end
end

# The third review of the extension gems found the pixel sizes of the glyph.
RSpec.describe "Ratatui::Widgets::BigText pixel sizes" do
  it "draws a letter with third height pixels" do
    buffer = Ratatui::Buffer.empty(Ratatui::Rect.new(0, 0, 8, 3))
    expect {
      Ratatui::Widgets::BigText.new("A", pixel_size: :third_height)
                    .render(buffer, Ratatui::Rect.new(0, 0, 8, 3))
    }.not_to raise_error
  end

  it "draws a letter with sextant pixels" do
    buffer = Ratatui::Buffer.empty(Ratatui::Rect.new(0, 0, 8, 3))
    expect {
      Ratatui::Widgets::BigText.new("A", pixel_size: :sextant)
                    .render(buffer, Ratatui::Rect.new(0, 0, 8, 3))
    }.not_to raise_error
  end

  it "draws a letter with octant pixels" do
    buffer = Ratatui::Buffer.empty(Ratatui::Rect.new(0, 0, 8, 2))
    expect {
      Ratatui::Widgets::BigText.new("A", pixel_size: :octant)
                    .render(buffer, Ratatui::Rect.new(0, 0, 8, 2))
    }.not_to raise_error
  end
end
