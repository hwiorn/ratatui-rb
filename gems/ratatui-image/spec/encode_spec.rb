# frozen_string_literal: true
require "base64"
require "zlib"
require "ratatui/image"

RSpec.describe Ratatui::Image do
  let(:png) { Base64.decode64("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGP4z8AAAAMBAQDJ/pLvAAAAAElFTkSuQmCC") }

  # allium: default/output
  it "encodes sixel with the upstream encoder" do
    cells = described_class.encode(png, "sixel", 2, 2, 1)
    expect(cells).to be_a(Array)
    expect(cells).to all(be_a(String))
    expect(cells.length).to eq(4)
    expect(cells.join).to include("\eP")
  end

  it "encodes kitty without writing to the terminal" do
    cells = described_class.encode(png, "kitty", 2, 2, 1)
    expect(cells.length).to eq(4)
    expect(cells.join).to include("\e_G")
  end

  it "rejects invalid bytes and dimensions" do
    expect { described_class.encode("invalid", "sixel", 2, 2, 1) }.to raise_error(ArgumentError)
    expect { described_class.encode(png, "unknown", 2, 2, 1) }.to raise_error(ArgumentError)
    expect { described_class.encode(png, "sixel", 0, 2, 1) }.to raise_error(ArgumentError)
  end
  # allium: default/limits
  it "rejects oversized input, grid and invalid kitty id" do
    expect { described_class.encode("x" * (16 * 1024 * 1024 + 1), "sixel", 2, 2, 1) }.to raise_error(ArgumentError)
    expect { described_class.encode(png, "sixel", 1000, 1000, 1) }.to raise_error(ArgumentError)
    expect { described_class.encode(png, "kitty", 2, 2, 0) }.to raise_error(ArgumentError)
  end
  it "exports protocol metadata and Kitty cleanup as plain JSON" do
    require "json"
    packet = JSON.parse(described_class.encode_packet(png, "kitty", 2, 2, 17))
    expect(packet.fetch("cells").length).to eq(4)
    expect(packet.fetch("cells").any? { |cell| cell.fetch("diff") == "width" }).to be(true)
    expect(packet.fetch("delete")).to include("a=d", "i=17")
  end

  it "renders Kitty metadata into a real core Frame" do
    require "ratatui"
    image = Ratatui::Image::ProtocolImage.new(png, protocol: "kitty", width: 2, height: 2, image_id: 17)
    terminal = Ratatui::Terminal.test(4, 3)
    terminal.draw do |frame|
      image.render(frame, Ratatui::Rect.new(1, 1, 2, 2))
      cell = frame.cell(1, 1)
      expect(cell.diff_option).to eq("width")
      expect(cell.diff_width).to eq(1)
      expect(cell.symbol).to include("\e_G")
    end
    expect(image.delete_sequence).to include("i=17")
  end

  it "rejects undersized viewport before writes" do
    require "ratatui"
    image = Ratatui::Image::ProtocolImage.new(png, protocol: "sixel", width: 2, height: 2)
    target = Ratatui::Buffer.filled(Ratatui::Rect.new(0, 0, 3, 3), Ratatui::Cell.new("#"))
    expect { image.render(target, Ratatui::Rect.new(0, 0, 1, 1)) }.to raise_error(ArgumentError)
    expect(target.lines).to eq(Array.new(3, "###"))
  end
  it "preserves Sixel forced width and covered-cell skip metadata" do
    require "ratatui"
    image = Ratatui::Image::ProtocolImage.new(png, protocol: "sixel", width: 2, height: 2)
    terminal = Ratatui::Terminal.test(2, 2)
    terminal.draw do |frame|
      image.render(frame, frame.area)
      expect(frame.cell(0, 0).diff_option).to eq("width")
      expect(frame.cell(0, 0).symbol).to include("\eP")
      [[1, 0], [0, 1], [1, 1]].each do |x, y|
        expect(frame.cell(x, y).diff_option).to eq("skip")
      end
    end
    expect(image.delete_sequence).to be_nil
  end

  it "retains the full Kitty image ID in foreground RGB" do
    require "ratatui"
    require "json"
    packet = JSON.parse(described_class.encode_packet(png, "kitty", 2, 2, 0x010203))
    expect(packet.fetch("cells").first.fetch("fg")).to eq([1, 2, 3])
    image = Ratatui::Image::ProtocolImage.new(png, protocol: "kitty", width: 2, height: 2, image_id: 0x010203)
    buffer = Ratatui::Buffer.empty(Ratatui::Rect.new(0, 0, 2, 2))
    image.render(buffer, buffer.area)
    expect(buffer.cell(0, 0).style.fg).to eq(Ratatui::Color.rgb(1, 2, 3))
  end
  it "rejects destinations outside the target before any writes" do
    require "ratatui"
    image = Ratatui::Image::ProtocolImage.new(png, protocol: "kitty", width: 2, height: 2, image_id: 19)
    target = Ratatui::Buffer.filled(Ratatui::Rect.new(0, 0, 2, 2), Ratatui::Cell.new("#"))
    expect { image.render(target, Ratatui::Rect.new(1, 0, 2, 2)) }.to raise_error(ArgumentError)
    expect(target.lines).to eq(["##", "##"])
  end

  it "accepts exact-fit placement on a nonzero-origin buffer" do
    require "ratatui"
    image = Ratatui::Image::ProtocolImage.new(png, protocol: "sixel", width: 2, height: 2)
    target = Ratatui::Buffer.empty(Ratatui::Rect.new(3, 4, 2, 2))
    image.render(target, target.area)
    expect(target.cell(3, 4).diff_width).to eq(1)
  end
  # allium: default/protocol-type
  it "rejects protocol objects without invoking implicit string conversion" do
    calls = 0
    protocol = Object.new
    protocol.define_singleton_method(:to_str) { calls += 1; "kitty" }
    [:encode, :encode_packet].each do |method|
      expect { described_class.public_send(method, png, protocol, 2, 2, 19) }.to raise_error(TypeError)
    end
    expect(calls).to eq(0)
  end
  # allium: default/input default/format
  it "encodes valid JPEG bytes through both protocols" do
    jpeg = File.binread(File.join(__dir__, "fixtures", "red.jpg"))
    expect(described_class.encode(jpeg, "sixel", 2, 2, 19).join).to include("\eP")
    packet = JSON.parse(described_class.encode_packet(jpeg, "kitty", 2, 2, 19))
    expect(packet.fetch("cells").first.fetch("symbol")).to include("\e_G")
  end

  # allium: default/format
  it "rejects an identifiable but unsupported GIF image" do
    gif = File.binread(File.join(__dir__, "fixtures", "blue.gif"))
    expect { described_class.encode(gif, "sixel", 2, 2, 19) }.to raise_error(ArgumentError, /only PNG and JPEG/)
  end
  # allium: default/limits
  it "rejects decoded dimensions above four million pixels before decoding" do
    chunk = lambda do |type, data|
      [data.bytesize].pack("N") + type + data + [Zlib.crc32(type + data)].pack("N")
    end
    header = [2001, 2000, 8, 2, 0, 0, 0].pack("NNC5")
    oversized = "\x89PNG\r\n\x1a\n".b + chunk.call("IHDR", header) +
                chunk.call("IDAT", Zlib::Deflate.deflate("\0")) + chunk.call("IEND", "")
    expect { described_class.encode(oversized, "sixel", 2, 2, 19) }
      .to raise_error(ArgumentError, /decoded image exceeds pixel limit/)
  end

  # allium: docs/requirements/extension-hotpaths.allium default image-draw
  %w[kitty sixel].each do |protocol|
    it "draws the #{protocol} packet with one native call" do
      image = Ratatui::Image::ProtocolImage.new(png, protocol: protocol, width: 5, height: 3)
      packet = JSON.parse(described_class.encode_packet(png, protocol, 5, 3, 1)).fetch("cells")
      target = Ratatui::Buffer.filled(Ratatui::Rect.new(2, 1, 8, 5), Ratatui::Cell.new("#"))
      expect(target).not_to receive(:set_cell)
      image.render(target, Ratatui::Rect.new(3, 2, 7, 4))
      drawn = 3.times.flat_map { |y| 5.times.map { |x| target.cell(3 + x, 2 + y) } }
      expect(drawn.map { |cell| [cell.symbol, cell.diff_option, cell.diff_width] })
        .to eq(packet.map { |entry| entry.values_at("symbol", "diff", "width") })
      colors = packet.map { |entry| entry.values_at("fg", "bg").map { |rgb| rgb ? Ratatui::Color.rgb(*rgb) : Ratatui::Color.named(:reset) } }
      expect(drawn.map { |cell| [cell.style.fg, cell.style.bg] }).to eq(colors)
      expect(target.content.count { |cell| cell.symbol == "#" }).to eq(8 * 5 - 15)
    end
  end

  # allium: docs/requirements/extension-hotpaths.allium default encode-concurrency
  it "lets other threads run while it encodes" do
    rows = ("\0".b + "\x40\x80\xC0".b * 1500) * 1500
    chunk = ->(type, data) { [data.bytesize].pack("N") + type + data + [Zlib.crc32(type + data)].pack("N") }
    large = "\x89PNG\r\n\x1a\n".b + chunk.("IHDR", [1500, 1500, 8, 2, 0, 0, 0].pack("NNCCCCC")) +
            chunk.("IDAT", Zlib.deflate(rows, 1)) + chunk.("IEND", "")
    clock = -> { Process.clock_gettime(Process::CLOCK_MONOTONIC) }
    ticks = []
    running = true
    ticker = Thread.new { (ticks << clock.call; sleep 0.001) while running }
    sleep 0.01 while ticks.empty?
    started = clock.call
    described_class.encode(large, "sixel", 20, 10, 1)
    finished = clock.call
    running = false
    ticker.join
    expect(ticks.count { |at| at.between?(started, finished) }).to be >= 5
  end
end
