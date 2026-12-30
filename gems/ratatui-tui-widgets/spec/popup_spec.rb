# frozen_string_literal: true

require "spec_helper"

RSpec.describe Ratatui::Widgets::Popup do
  let(:area) { Ratatui::Rect.new(0, 0, 20, 10) }

  # The row and the column of the top left corner of the popup.
  def corner(buffer)
    (0...area.height).each do |y|
      (0...area.width).each do |x|
        return [x, y] if buffer.cell(x, y).symbol == "╭"
      end
    end
    nil
  end

  it "centers the popup in the area" do
    buffer = Ratatui::Buffer.empty(area)
    described_class.new("hi").render(buffer, area)
    x, y = corner(buffer)
    expect([x, y]).to eq([8, 3])
  end

  it "draws the body inside the border" do
    buffer = Ratatui::Buffer.empty(area)
    described_class.new("hi").render(buffer, area)
    x, y = corner(buffer)
    expect(buffer.cell(x + 1, y + 1).symbol).to eq("h")
    expect(buffer.cell(x + 2, y + 1).symbol).to eq("i")
  end

  it "draws a title on the top border" do
    buffer = Ratatui::Buffer.empty(area)
    popup = described_class.new("hi")
    popup.title = "tui-popup"
    popup.render(buffer, area)
    x, y = corner(buffer)
    expect(buffer.cell(x + 1, y).symbol).to eq("t")
  end

  it "clears the area under the popup" do
    buffer = Ratatui::Buffer.empty(area)
    buffer.set_string(0, 0, "XXXXXXXXXXXXXXXXXXXX", Ratatui::Style.new)
    described_class.new("hi").render(buffer, area)
    x, y = corner(buffer)
    expect(buffer.cell(x + 1, y + 1).symbol).to eq("h")
    expect(buffer.cell(x, y + 2).symbol).to eq("╰")
  end

  it "keeps the popup inside the area when it does not fit" do
    buffer = Ratatui::Buffer.empty(Ratatui::Rect.new(0, 0, 4, 3))
    described_class.new("a long body").render(buffer, Ratatui::Rect.new(0, 0, 4, 3))
    expect(buffer.cell(0, 0).symbol).to eq("╭")
  end
end

# The review of the extension gems found the edges of the popup.
RSpec.describe "Ratatui::Widgets::Popup edges" do
  it "draws nothing into an area of one cell" do
    buffer = Ratatui::Buffer.empty(Ratatui::Rect.new(0, 0, 1, 3))
    Ratatui::Widgets::Popup.new("hi").render(buffer, Ratatui::Rect.new(0, 0, 1, 3))
    expect(buffer.cell(0, 0).symbol).to eq(" ")
  end

  it "keeps the text inside the border" do
    area = Ratatui::Rect.new(0, 0, 6, 3)
    buffer = Ratatui::Buffer.empty(area)
    Ratatui::Widgets::Popup.new("hello there").render(buffer, area)
    # The popup is six cells wide, so only four cells of the text are drawn.
    expect(buffer.cell(1, 1).symbol).to eq("h")
    expect(buffer.cell(4, 1).symbol).to eq("l")
    expect(buffer.cell(5, 1).symbol).to eq("│")
    expect(buffer.cell(6, 1)).to be_nil
  end

  it "keeps the title inside the border" do
    area = Ratatui::Rect.new(0, 0, 6, 3)
    buffer = Ratatui::Buffer.empty(area)
    popup = Ratatui::Widgets::Popup.new("hi")
    popup.title = "long title"
    popup.render(buffer, area)
    # The popup is four cells wide, so the title has two cells.
    expect(buffer.cell(2, 0).symbol).to eq("l")
    expect(buffer.cell(3, 0).symbol).to eq("o")
    expect(buffer.cell(4, 0).symbol).to eq("╮")
  end
end

# The third review of the extension gems found the width of the text.
RSpec.describe "Ratatui::Widgets::Popup width" do
  it "counts the cells of a wide character" do
    area = Ratatui::Rect.new(0, 0, 10, 3)
    buffer = Ratatui::Buffer.empty(area)
    Ratatui::Widgets::Popup.new("한글").render(buffer, area)
    # The popup is six cells wide: four for the text and two for the border.
    # It sits in the middle of the area, so it starts in the third cell.
    expect(buffer.cell(2, 0).symbol).to eq("╭")
    expect(buffer.cell(3, 1).symbol).to eq("한")
    expect(buffer.cell(7, 1).symbol).to eq("│")
  end

  it "keeps the border when the text is wide" do
    area = Ratatui::Rect.new(0, 0, 5, 3)
    buffer = Ratatui::Buffer.empty(area)
    Ratatui::Widgets::Popup.new("가나다").render(buffer, area)
    expect(buffer.cell(4, 1).symbol).to eq("│")
  end
end
