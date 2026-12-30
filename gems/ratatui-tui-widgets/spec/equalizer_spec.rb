# frozen_string_literal: true

require "spec_helper"

RSpec.describe Ratatui::Widgets::Equalizer do
  let(:area) { Ratatui::Rect.new(0, 0, 6, 4) }

  it "draws a bar for every band" do
    buffer = Ratatui::Buffer.empty(area)
    described_class.new(bands: [0.5, 0.5]).render(buffer, area)
    expect(buffer.cell(0, 3).symbol).to eq("▌")
    expect(buffer.cell(2, 3).symbol).to eq("▌")
  end

  it "draws the bar from the bottom up" do
    buffer = Ratatui::Buffer.empty(area)
    described_class.new(bands: [0.5]).render(buffer, area)
    expect(buffer.cell(0, 3).symbol).to eq("▌")
    expect(buffer.cell(0, 2).symbol).to eq("▌")
    expect(buffer.cell(0, 1).symbol).to eq(" ")
  end

  it "colors the bar from green to red" do
    buffer = Ratatui::Buffer.empty(area)
    described_class.new(bands: [1.0]).render(buffer, area)
    bottom = buffer.cell(0, 3).style.fg
    top = buffer.cell(0, 0).style.fg
    expect(bottom).not_to eq(top)
    expect(bottom.to_s).to eq("#00FF00")
    expect(top.to_s).to start_with("#FF")
  end

  it "keeps a band inside the area" do
    buffer = Ratatui::Buffer.empty(area)
    described_class.new(bands: [2.0]).render(buffer, area)
    expect(buffer.cell(0, 0).symbol).to eq("▌")
    expect(buffer.cell(0, 4)).to be_nil
  end
end

# The review of the extension gems found the edges of the equalizer.
RSpec.describe "Ratatui::Widgets::Equalizer edges" do
  it "keeps the bands inside the area" do
    buffer = Ratatui::Buffer.empty(Ratatui::Rect.new(0, 0, 4, 4))
    Ratatui::Widgets::Equalizer.new(bands: [1.0, 1.0, 1.0]).render(buffer, Ratatui::Rect.new(0, 0, 4, 4))
    expect(buffer.cell(2, 3).symbol).to eq("▌")
    expect(buffer.cell(4, 3)).to be_nil
  end
end
