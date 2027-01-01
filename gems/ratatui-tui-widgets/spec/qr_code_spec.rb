# frozen_string_literal: true
require "spec_helper"

RSpec.describe "QRCode" do
  # allium: default/encoding
  it "matches the reference encoder modules" do
    require "rqrcode"
    code = Ratatui::Widgets::QRCode.new("hello", mode: :cells)
    expect(code.modules).to eq(RQRCode::QRCode.new("hello", level: :m).modules)
    expect(code.size).to eq(code.modules.length + 8)
  end

  # allium: default/encoding
  it "does not expose mutable internal modules" do
    code = Ratatui::Widgets::QRCode.new("hello", mode: :cells)
    modules = code.modules
    modules[0].clear
    expect(code.modules[0].length).to eq(code.size - 8)
  end

  # allium: default/quiet-zone
  it "renders a quiet zone and preserves outside cells" do
    code = Ratatui::Widgets::QRCode.new("hello", mode: :cells)
    size = code.size
    target = Ratatui::Buffer.filled(Ratatui::Rect.new(0, 0, size + 4, size + 2), Ratatui::Cell.new("#"))
    code.render(target, Ratatui::Rect.new(2, 1, size, size))
    expect(target.cell(2, 1).style.bg).to eq(Ratatui::Color.named(:white))
    expect(target.cell(6, 5).style.bg).to eq(Ratatui::Color.named(:black))
    expect(target.cell(1, 1).symbol).to eq("#")
    expect(target.cell(size + 2, 1).symbol).to eq("#")
  end

  # allium: default/full-symbol
  it "rejects insufficient area before writing any cell" do
    code = Ratatui::Widgets::QRCode.new("hello", mode: :cells)
    target = Ratatui::Buffer.filled(Ratatui::Rect.new(0, 0, 5, 5), Ratatui::Cell.new("#"))
    expect { code.render(target, target.area) }.to raise_error(ArgumentError)
    expect(target.lines).to eq(Array.new(5, "#####"))
  end

  # allium: default/bounds
  it "renders through a real frame" do
    code = Ratatui::Widgets::QRCode.new("hello", mode: :cells)
    terminal = Ratatui::Terminal.test(code.size, code.size)
    terminal.draw { |frame| code.render(frame, frame.area) }
    expect(terminal.cell(4, 4).style.bg).to eq(Ratatui::Color.named(:black))
  end
  # allium: default/bounds
  it "packs two module rows into each default terminal row" do
    code = Ratatui::Widgets::QRCode.new("hello")
    expect(code.height).to eq((code.size + 1) / 2)
    target = Ratatui::Buffer.empty(Ratatui::Rect.new(0, 0, code.size, code.height))
    code.render(target, target.area)
    code.size.times do |x|
      code.height.times do |y|
        pixels = [y * 2, y * 2 + 1].map do |row|
          row >= 4 && row < code.size - 4 && x >= 4 && x < code.size - 4 && code.modules[row - 4][x - 4]
        end
        expected = pixels[0] ? (pixels[1] ? "█" : "▀") : (pixels[1] ? "▄" : " ")
        cell = target.cell(x, y)
        expect(cell.symbol).to eq(expected)
        # allium: default/quiet-zone — dark modules and padding keep contrast.
        expect(cell.style.fg).to eq(Ratatui::Color.named(:black))
        expect(cell.style.bg).to eq(Ratatui::Color.named(:white))
      end
    end
  end

  # allium: default/target-containment
  it "rejects an offset footprint outside its target atomically" do
    code = Ratatui::Widgets::QRCode.new("hello")
    target = Ratatui::Buffer.filled(Ratatui::Rect.new(0, 0, code.size, code.size), Ratatui::Cell.new("#"))
    expect { code.render(target, Ratatui::Rect.new(1, 0, code.size, code.size)) }.to raise_error(ArgumentError)
    expect(target.cell(1, 0).symbol).to eq("#")
  end

  # allium: default/encoder-errors
  it "exposes encoder input errors as ArgumentError" do
    expect { Ratatui::Widgets::QRCode.new(nil) }.to raise_error(ArgumentError)
    expect { Ratatui::Widgets::QRCode.new("x" * 5000) }.to raise_error(ArgumentError)
  end
  # allium: default/utf8-input
  it "encodes Korean UTF-8 text with reference matrix parity" do
    require "rqrcode"
    text = "안녕하세요 QR 테스트"
    expect(Ratatui::Widgets::QRCode.new(text).modules).to eq(RQRCode::QRCode.new(text, level: :m).modules)
  end

  # allium: default/utf8-input
  it "rejects malformed UTF-8 instead of encoding invalid text" do
    text = [255, 254].pack("C*").force_encoding(Encoding::UTF_8)
    expect { Ratatui::Widgets::QRCode.new(text) }.to raise_error(ArgumentError)
  end
end
