# frozen_string_literal: true
require "spec_helper"

RSpec.describe "QRCode" do
  it "matches the reference encoder modules" do
    require "rqrcode"
    code = Ratatui::Widgets::QRCode.new("hello")
    expect(code.modules).to eq(RQRCode::QRCode.new("hello", level: :m).modules)
    expect(code.size).to eq(code.modules.length + 8)
  end

  it "does not expose mutable internal modules" do
    code = Ratatui::Widgets::QRCode.new("hello")
    modules = code.modules
    modules[0].clear
    expect(code.modules[0].length).to eq(code.size - 8)
  end

  it "renders a quiet zone and preserves outside cells" do
    code = Ratatui::Widgets::QRCode.new("hello")
    size = code.size
    target = Ratatui::Buffer.filled(Ratatui::Rect.new(0, 0, size + 4, size + 2), Ratatui::Cell.new("#"))
    code.render(target, Ratatui::Rect.new(2, 1, size, size))
    expect(target.cell(2, 1).style.bg).to eq(Ratatui::Color.named(:white))
    expect(target.cell(6, 5).style.bg).to eq(Ratatui::Color.named(:black))
    expect(target.cell(1, 1).symbol).to eq("#")
    expect(target.cell(size + 2, 1).symbol).to eq("#")
  end

  it "rejects insufficient area before writing any cell" do
    code = Ratatui::Widgets::QRCode.new("hello")
    target = Ratatui::Buffer.filled(Ratatui::Rect.new(0, 0, 5, 5), Ratatui::Cell.new("#"))
    expect { code.render(target, target.area) }.to raise_error(ArgumentError)
    expect(target.lines).to eq(Array.new(5, "#####"))
  end

  it "renders through a real frame" do
    code = Ratatui::Widgets::QRCode.new("hello")
    terminal = Ratatui::Terminal.test(code.size, code.size)
    terminal.draw { |frame| code.render(frame, frame.area) }
    expect(terminal.cell(4, 4).style.bg).to eq(Ratatui::Color.named(:black))
  end
end
