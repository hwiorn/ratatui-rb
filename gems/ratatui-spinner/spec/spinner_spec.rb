# frozen_string_literal: true

require "spec_helper"

RSpec.describe Ratatui::Spinner do
  let(:area) { Ratatui::Rect.new(2, 1, 4, 1) }

  it "shows the first frame of its style" do
    spinner = described_class.new
    expect(spinner.symbol).to eq("⠋")
  end

  it "advances one frame per tick" do
    spinner = described_class.new
    spinner.tick!
    expect(spinner.symbol).to eq("⠙")
    expect(spinner.tick).to eq(1)
  end

  it "wraps around the frames" do
    spinner = described_class.new
    described_class::FRAMES[:dots].length.times { spinner.tick! }
    expect(spinner.symbol).to eq("⠋")
  end

  it "keeps the style of the drawn cell" do
    spinner = described_class.new(style: Ratatui::Style.new.fg(:red))
    buffer = Ratatui::Buffer.empty(Ratatui::Rect.new(0, 0, 4, 2))
    spinner.render(buffer, area)
    expect(buffer.cell(2, 1).symbol).to eq("⠋")
    expect(buffer.cell(2, 1).style.fg).to eq(Ratatui::Color.named(:red))
  end

  it "draws into a frame during a draw block" do
    spinner = described_class.new
    terminal = Ratatui::Terminal.test(4, 2)
    terminal.draw { |frame| spinner.render(frame, frame.area) }
    expect(terminal.cell(0, 0).symbol).to eq("⠋")
  ensure
    terminal&.close
  end

  it "raises for an unknown style" do
    expect { described_class.new(name: :unknown) }.to raise_error(ArgumentError)
  end
end

# The review of the extension gems found the edges of the spinner.
RSpec.describe "Ratatui::Spinner edges" do
  let(:area) { Ratatui::Rect.new(0, 0, 2, 2) }

  it "draws nothing into an area without a width" do
    buffer = Ratatui::Buffer.empty(area)
    buffer.set_cell(0, 0, Ratatui::Cell.new("x"))
    described_class = Ratatui::Spinner.new
    described_class.render(buffer, Ratatui::Rect.new(0, 0, 0, 1))
    expect(buffer.cell(0, 0).symbol).to eq("x")
  end

  it "draws nothing into an area without a height" do
    buffer = Ratatui::Buffer.empty(area)
    buffer.set_cell(1, 1, Ratatui::Cell.new("x"))
    Ratatui::Spinner.new.render(buffer, Ratatui::Rect.new(1, 1, 1, 0))
    expect(buffer.cell(1, 1).symbol).to eq("x")
  end

  it "does not let the caller change the frames of every spinner" do
    spinner = Ratatui::Spinner.new
    spinner.frames.clear
    expect(Ratatui::Spinner.new.symbol).to eq("⠋")
  end
end
