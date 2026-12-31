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
end
