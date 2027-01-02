# frozen_string_literal: true
require "ratatui"
require "ratatui/tachyonfx"

RSpec.describe Ratatui::Tachyonfx do
  it "returns final RGB colors from the real upstream effect" do
    colors = described_class.fade_rgb(["ab"], [[0, 0, 0], [0, 0, 0]], [255, 0, 0], 100, 100)
    expect(colors).to eq([[255, 0, 0], [255, 0, 0]])
  end

  it "keeps initial colors at zero elapsed time" do
    expect(described_class.fade_rgb(["a"], [[0, 255, 0]], [255, 0, 0], 100, 0)).to eq([[0, 255, 0]])
  end

  it "rejects invalid timing and color input" do
    expect { described_class.fade_rgb(["a"], [[0, 0, 0]], [255, 0, 0], 0, 0) }.to raise_error(ArgumentError)
    expect { described_class.fade_rgb(["a"], [], [255, 0, 0], 100, 0) }.to raise_error(ArgumentError)
  end

  it "applies to a real Frame without sharing native types" do
    terminal = Ratatui::Terminal.test(3, 1)
    effect = Ratatui::Tachyonfx::FadeTo.new([255, 0, 0], duration_ms: 100)
    terminal.draw do |frame|
      frame.set_string(0, 0, "abc", Ratatui::Style.new.fg(:black))
      effect.render(frame, frame.area, elapsed_ms: 100)
    end
    expect(terminal.line(0)).to eq("abc")
    expect(terminal.cell(0, 0).style.fg).to eq(Ratatui::Color.rgb(255, 0, 0))
  end
  it "handles an empty grid and rejects over-limit dimensions" do
    expect(described_class.fade_rgb([], [], [0, 0, 0], 100, 50)).to eq([])
    expect { described_class.fade_rgb([" " * 65536], [], [0, 0, 0], 100, 50) }.to raise_error(ArgumentError)
  end
  # allium: default/terminal-palette
  it "preserves terminal-dependent colors while fading supported cells" do
    terminal = Ratatui::Terminal.test(4, 1)
    effect = Ratatui::Tachyonfx::FadeTo.new([255, 0, 0], duration_ms: 100)
    terminal.draw do |frame|
      frame.set_string(0, 0, "abcd", Ratatui::Style.new)
      frame.set_cell(1, 0, Ratatui::Cell.new("b").set_fg(:light_red))
      frame.set_cell(2, 0, Ratatui::Cell.new("c").set_fg(Ratatui::Color.indexed(42)))
      frame.set_cell(3, 0, Ratatui::Cell.new("d").set_fg(Ratatui::Color.rgb(0, 0, 0)))
      before = 3.times.map { |x| frame.cell(x, 0).style.fg }
      effect.render(frame, frame.area, elapsed_ms: 100)
      expect(3.times.map { |x| frame.cell(x, 0).style.fg }).to eq(before)
      expect(frame.cell(3, 0).style.fg).to eq(Ratatui::Color.rgb(255, 0, 0))
    end
    expect(terminal.line(0)).to eq("abcd")
  end

  it "clamps elapsed time and progresses each RGB channel at intermediate time" do
    halfway = described_class.fade_rgb(["a"], [[0, 0, 0]], [200, 100, 50], 100, 50).first
    expect(halfway.zip([200, 100, 50]).all? { |value, final| value.positive? && value < final }).to be(true)
    expect(described_class.fade_rgb(["a"], [[0, 0, 0]], [200, 100, 50], 100, 200)).to eq([[200, 100, 50]])
    expect { described_class.fade_rgb(["a"], [[0, 0, 0]], [0, 0, 0], -1, 0) }.to raise_error(RangeError)
    expect { described_class.fade_rgb(["a"], [[0, 0, 0]], [0, 0, 0], 100, 2**32) }.to raise_error(RangeError)
  end

  # allium: default/fade-cost
  it "gives every cell the color of a cell by cell fade" do
    known = { black: [0, 0, 0], red: [255, 0, 0], green: [0, 128, 0], blue: [0, 0, 255], white: [255, 255, 255] }
    kept = [:reset, :yellow, :magenta, :cyan, :gray, :dark_gray, :light_blue, Ratatui::Color.indexed(1)]
    area = Ratatui::Rect.new(2, 1, 9, 3)
    sources = Array.new(27) do |index|
      case index % 3
      when 0 then known.to_a[index / 3 % known.size]
      when 1 then [kept[index / 3 % kept.size], nil]
      else [Ratatui::Color.rgb(index * 9, 255 - index, index), [index * 9, 255 - index, index]]
      end
    end
    [0, 1, 250, 999, 1000, 5000].each do |elapsed|
      buffer = Ratatui::Buffer.filled(Ratatui::Rect.new(0, 0, 12, 5), Ratatui::Cell.new("#").set_fg(:red).set_bg(:blue))
      sources.each_with_index { |(color, _), i| buffer.set_cell(2 + i % 9, 1 + i / 9, Ratatui::Cell.new("x").set_fg(color)) }
      before = buffer.content
      Ratatui::Tachyonfx::FadeTo.new([10, 200, 90], duration_ms: 1000).render(buffer, area, elapsed_ms: elapsed)
      sources.each_with_index do |(_, rgb), i|
        x, y = 2 + i % 9, 1 + i / 9
        expected = before[y * 12 + x].style.fg
        expected = Ratatui::Color.rgb(*described_class.fade_rgb(["a"], [rgb], [10, 200, 90], 1000, elapsed)[0]) if rgb
        expect(buffer.cell(x, y).style.fg).to eq(expected), "cell #{i} at #{elapsed}"
        expect(buffer.cell(x, y).symbol).to eq("x")
      end
      outside = (0...60).reject { |i| (2...11).cover?(i % 12) && (1...4).cover?(i / 12) }
      expect(outside.map { |i| buffer.content[i].style }).to eq(outside.map { |i| before[i].style })
    end
  end

  it "does not allocate per cell" do
    effect = Ratatui::Tachyonfx::FadeTo.new([0, 0, 0], duration_ms: 1000)
    buffer = Ratatui::Buffer.filled(Ratatui::Rect.new(0, 0, 200, 50), Ratatui::Cell.new("x").set_fg(:red))
    effect.render(buffer, buffer.area, elapsed_ms: 1)
    before = GC.stat(:total_allocated_objects)
    effect.render(buffer, buffer.area, elapsed_ms: 1)
    expect(GC.stat(:total_allocated_objects) - before).to be < 50
  end

  it "fades a grid wider than one native row and rejects a target too small" do
    buffer = Ratatui::Buffer.filled(Ratatui::Rect.new(0, 0, 3001, 1), Ratatui::Cell.new("x").set_fg(:black))
    effect = Ratatui::Tachyonfx::FadeTo.new([1, 2, 3], duration_ms: 1)
    effect.render(buffer, buffer.area, elapsed_ms: 1)
    expect(buffer.foregrounds(buffer.area)).to eq([1, 1, 2, 3].pack("C4") * 3001)
    expect { effect.render(buffer, Ratatui::Rect.new(0, 0, 1, 2), elapsed_ms: 1) }.to raise_error(ArgumentError)
  end

  # allium: default/small-fade
  it "costs less for one cell than for a thousand" do
    effect = Ratatui::Tachyonfx::FadeTo.new([1, 2, 3], duration_ms: 1000)
    buffer = Ratatui::Buffer.filled(Ratatui::Rect.new(0, 0, 1000, 1), Ratatui::Cell.new("x").set_fg(:red))
    time = lambda do |width|
      area = Ratatui::Rect.new(0, 0, width, 1)
      Array.new(300) do
        started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
        effect.render(buffer, area, elapsed_ms: 1)
        Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
      end.min
    end
    expect(time.call(1)).to be < time.call(1000) / 3
  end

  it "fades every number of cells around a row of the scratch buffer" do
    effect = Ratatui::Tachyonfx::FadeTo.new([1, 2, 3], duration_ms: 1)
    buffer = Ratatui::Buffer.empty(Ratatui::Rect.new(0, 0, 2001, 1))
    [0, 1, 2, 999, 1000, 1001, 1999, 2000, 2001].each do |width|
      area = Ratatui::Rect.new(0, 0, width, 1)
      buffer.set_foregrounds(buffer.area, [2, 0, 0, 1].pack("C4") * 2001)
      effect.render(buffer, area, elapsed_ms: 1)
      expect(buffer.foregrounds(buffer.area)).to eq([1, 1, 2, 3].pack("C4") * width + [2, 0, 0, 1].pack("C4") * (2001 - width))
    end
  end
end
