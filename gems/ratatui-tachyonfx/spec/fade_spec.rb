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

end
