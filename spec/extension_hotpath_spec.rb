# frozen_string_literal: true

# allium: docs/requirements/extension-hotpaths.allium default native-copy
RSpec.describe "Ratatui::Buffer#copy_viewport_to" do
  def rect(...) = Ratatui::Rect.new(...)

  def cells(buffer)
    buffer.content.map { |cell| [cell.symbol, cell.style, cell.diff_option, cell.diff_width] }
  end

  # The cell by cell copy that ScrollView did before the native method.
  def copy_by_cell(source, target, area, offset_x, offset_y)
    bounds = target.area
    width = [area.width, source.area.width - offset_x].min
    height = [area.height, source.area.height - offset_y].min
    height.times do |row|
      width.times do |column|
        x = area.x + column
        y = area.y + row
        next if x < bounds.x || y < bounds.y || x >= bounds.right || y >= bounds.bottom

        cell = source.cell(offset_x + column, offset_y + row)
        glyph = Ratatui::Span.raw(cell.symbol).width
        if column + glyph > width || x + glyph > bounds.right
          cell = Ratatui::Cell.new(" ").set_style(cell.style)
        end
        target.set_cell(x, y, cell)
      end
    end
  end

  def sample_source
    source = Ratatui::Buffer.empty(rect(0, 0, 14, 6))
    6.times do |y|
      style = Ratatui::Style.new.fg(y.even? ? :red : :blue).add_modifier(:bold)
      source.set_string(0, y, ["a界bc한글d", "e\u0301x👩‍👩‍👧‍👦yz界"][y % 2], style)
    end
    source.set_cell(3, 2, Ratatui::Cell.new("s").with_diff_option("skip", 0))
    source
  end

  it "matches the cell by cell copy at every position, size and offset" do
    source = sample_source
    compared = 0
    [0, 2, 5, 9].product([0, 1, 4], [1, 2, 5, 14, 20], [1, 3, 8], [0, 1, 2, 7, 13], [0, 3, 5]) do |x, y, w, h, ox, oy|
      native, expected = Array.new(2) { Ratatui::Buffer.filled(rect(2, 1, 9, 5), Ratatui::Cell.new("#")) }
      source.copy_viewport_to(native, rect(x, y, w, h), ox, oy)
      copy_by_cell(source, expected, rect(x, y, w, h), ox, oy)
      expect(cells(native)).to eq(cells(expected)), "differs at #{[x, y, w, h, ox, oy]}"
      compared += 1
    end
    expect(compared).to eq(2700)
  end

  it "copies into a frame, clipped to it" do
    terminal = Ratatui::Terminal.test(4, 2)
    source = Ratatui::Buffer.empty(rect(0, 0, 4, 2))
    source.set_string(0, 0, "abcd", Ratatui::Style.new.fg(:red))
    terminal.draw { |frame| source.copy_viewport_to(frame, rect(2, 1, 4, 2), 1, 0) }
    expect(terminal.lines).to eq(["    ", "  bc"])
    expect(terminal.cell(2, 1).style.fg).to eq(source.cell(1, 0).style.fg)
  end

  it "reads the original cells when a buffer is copied onto itself" do
    buffer = Ratatui::Buffer.empty(rect(0, 0, 5, 1))
    buffer.set_string(0, 0, "abcde", Ratatui::Style.new)
    buffer.copy_viewport_to(buffer, rect(1, 0, 4, 1), 0, 0)
    expect(buffer.lines).to eq(["aabcd"])
  end

  it "reads offsets from the corner of a source that is not at the origin" do
    source = Ratatui::Buffer.empty(rect(7, 3, 3, 1))
    source.set_string(7, 3, "xyz", Ratatui::Style.new)
    target = Ratatui::Buffer.empty(rect(0, 0, 2, 1))
    source.copy_viewport_to(target, rect(0, 0, 2, 1), 1, 0)
    expect(target.lines).to eq(["yz"])
  end

  it "copies nothing for an offset past the source or an empty area" do
    source = Ratatui::Buffer.filled(rect(0, 0, 2, 2), Ratatui::Cell.new("x"))
    target = Ratatui::Buffer.empty(rect(0, 0, 2, 1))
    source.copy_viewport_to(target, rect(0, 0, 2, 1), 2, 0)
    source.copy_viewport_to(target, rect(0, 0, 2, 1), 0, 65_535)
    source.copy_viewport_to(target, rect(0, 0, 0, 0), 0, 0)
    source.copy_viewport_to(target, rect(65_535, 65_535, 0, 0), 0, 0)
    expect(target.lines).to eq(["  "])
  end

  it "copies a cell with a forced width whole, whatever its symbol measures" do
    symbol = "\e_Ga=T;#{"QUJD" * 50}\e\\x"
    source = Ratatui::Buffer.empty(rect(0, 0, 2, 1))
    source.set_cell(0, 0, Ratatui::Cell.new(symbol).with_diff_option("width", 1))
    source.set_cell(1, 0, Ratatui::Cell.new("界").with_diff_option("width", 1))
    target = Ratatui::Buffer.filled(rect(0, 0, 3, 1), Ratatui::Cell.new("#"))
    source.copy_viewport_to(target, rect(1, 0, 2, 1), 0, 0)
    expect(cells(target).drop(1)).to eq(cells(source))
  end

  it "rejects a forced width past the target row before it writes" do
    source = Ratatui::Buffer.filled(rect(0, 0, 3, 1), Ratatui::Cell.new("x"))
    source.set_cell(1, 0, Ratatui::Cell.new("w").with_diff_option("width", 2))
    target = Ratatui::Buffer.empty(rect(0, 0, 2, 1))
    expect { source.copy_viewport_to(target, rect(0, 0, 2, 1), 0, 0) }.to raise_error(ArgumentError)
    expect(target.lines).to eq(["  "])
  end

  it "rejects another target and a frame kept after its draw block" do
    source = Ratatui::Buffer.empty(rect(0, 0, 1, 1))
    kept = nil
    Ratatui::Terminal.test(1, 1).draw { |frame| kept = frame }
    expect { source.copy_viewport_to("x", rect(0, 0, 1, 1), 0, 0) }.to raise_error(TypeError)
    expect { source.copy_viewport_to(kept, rect(0, 0, 1, 1), 0, 0) }.to raise_error(RuntimeError)
  end

  it "accounts for long symbols it adds and removes" do
    require "objspace"
    long = Ratatui::Buffer.filled(rect(0, 0, 1, 1), Ratatui::Cell.new("e" + "\u0301" * 5000))
    short = Ratatui::Buffer.empty(rect(0, 0, 1, 1))
    target = Ratatui::Buffer.empty(rect(0, 0, 1, 1))
    before = ObjectSpace.memsize_of(target)
    long.copy_viewport_to(target, rect(0, 0, 1, 1), 0, 0)
    expect(ObjectSpace.memsize_of(target)).to be >= before + 10_000
    short.copy_viewport_to(target, rect(0, 0, 1, 1), 0, 0)
    expect(ObjectSpace.memsize_of(target)).to eq(before)
  end
end

# allium: docs/requirements/extension-hotpaths.allium default foreground-exchange
RSpec.describe "Foreground colors in bulk" do
  def rect(...) = Ratatui::Rect.new(...)

  colors = [
    [nil, [0, 0, 0, 0]], [:reset, [0, 0, 0, 0]], [Ratatui::Color.rgb(1, 2, 3), [1, 1, 2, 3]],
    [:black, [2, 0, 0, 0]], [:red, [2, 0, 0, 1]], [:green, [2, 0, 0, 2]], [:yellow, [2, 0, 0, 3]],
    [:blue, [2, 0, 0, 4]], [:magenta, [2, 0, 0, 5]], [:cyan, [2, 0, 0, 6]], [:gray, [2, 0, 0, 7]],
    [:dark_gray, [2, 0, 0, 8]], [:light_red, [2, 0, 0, 9]], [:light_green, [2, 0, 0, 10]],
    [:light_yellow, [2, 0, 0, 11]], [:light_blue, [2, 0, 0, 12]], [:light_magenta, [2, 0, 0, 13]],
    [:light_cyan, [2, 0, 0, 14]], [:white, [2, 0, 0, 15]], [Ratatui::Color.indexed(200), [3, 0, 0, 200]]
  ]

  it "reads and writes back every kind of color" do
    row = Ratatui::Buffer.empty(rect(4, 2, colors.size, 1))
    colors.each_with_index do |(color, _), x|
      cell = Ratatui::Cell.new("x")
      row.set_cell(4 + x, 2, color ? cell.set_fg(color) : cell)
    end
    packed = row.foregrounds(row.area)
    expect(packed.encoding).to eq(Encoding::BINARY)
    expect(packed.bytes.each_slice(4).to_a).to eq(colors.map(&:last))

    copy = Ratatui::Buffer.filled(row.area, Ratatui::Cell.new("y").set_bg(:blue))
    copy.set_foregrounds(copy.area, packed)
    expect(copy.content.map { |cell| cell.style.fg }).to eq(row.content.map { |cell| cell.style.fg })
    expect(copy.content.map(&:symbol).uniq).to eq(["y"])
    expect(copy.content.map { |cell| cell.style.bg }.uniq).to eq([Ratatui::Color.named(:blue)])
  end

  it "touches only the asked part, in rows, of a frame" do
    terminal = Ratatui::Terminal.test(3, 2)
    red = [2, 0, 0, 1].pack("C4")
    terminal.draw do |frame|
      frame.set_foregrounds(rect(1, 0, 2, 2), red + [1, 9, 8, 7].pack("C4") + red + red)
      expect(frame.foregrounds(rect(2, 0, 1, 2)).bytes).to eq([1, 9, 8, 7, 2, 0, 0, 1])
      expect(frame.foregrounds(rect(0, 0, 1, 2)).bytes).to eq([0] * 8)
      expect(frame.foregrounds(rect(0, 0, 0, 0))).to eq("")
    end
    expect(terminal.cell(2, 0).style.fg).to eq(Ratatui::Color.rgb(9, 8, 7))
  end

  it "rejects an area outside, a wrong length and an unknown kind before it writes" do
    buffer = Ratatui::Buffer.empty(rect(1, 1, 2, 1))
    good = [1, 5, 5, 5].pack("C4")
    [rect(0, 1, 2, 1), rect(1, 1, 3, 1), rect(1, 0, 1, 2), rect(65_534, 1, 1, 1)].each do |area|
      expect { buffer.foregrounds(area) }.to raise_error(ArgumentError)
      expect { buffer.set_foregrounds(area, good * (area.width * area.height)) }.to raise_error(ArgumentError)
    end
    ["", good, good * 3, good + "\x04\0\0\0".b, good + [2, 0, 0, 16].pack("C4")].each do |packed|
      expect { buffer.set_foregrounds(buffer.area, packed) }.to raise_error(ArgumentError)
    end
    expect { buffer.set_foregrounds(buffer.area, nil) }.to raise_error(TypeError)
    expect(buffer.foregrounds(buffer.area).bytes.uniq).to eq([0])
  end

  it "rejects a frame kept after its draw block" do
    kept = nil
    Ratatui::Terminal.test(1, 1).draw { |frame| kept = frame }
    expect { kept.foregrounds(rect(0, 0, 1, 1)) }.to raise_error(RuntimeError)
    expect { kept.set_foregrounds(rect(0, 0, 1, 1), "\0" * 4) }.to raise_error(RuntimeError)
  end
end
