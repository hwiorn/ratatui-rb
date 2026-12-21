# frozen_string_literal: true

require "spec_helper"

def any_nonblank?(buffer, width, height)
  (0...height).any? { |y| (0...width).any? { |x| buffer.cell(x, y).symbol != " " } }
end

RSpec.describe Ratatui::Widgets::BarChart do
  it "renders bars into a buffer" do
    bars = [
      Ratatui::Widgets::Bar.new(5).label("a"),
      Ratatui::Widgets::Bar.new(8).label("b"),
    ]
    chart = described_class.new(bars).bar_width(1).bar_gap(1).max(10)
    buffer = Ratatui::Buffer.empty(Ratatui::Rect.new(0, 0, 6, 5))
    chart.render(Ratatui::Rect.new(0, 0, 6, 5), buffer)
    expect(any_nonblank?(buffer, 6, 5)).to be(true)
  end

  it "accepts a bar group and direction" do
    group = Ratatui::Widgets::BarGroup.new([Ratatui::Widgets::Bar.new(3)]).label("g")
    chart = described_class.new([]).data(group).direction(:horizontal)
    expect(chart).to be_a(described_class)
  end

  it "rejects an unknown direction" do
    expect { described_class.new([]).direction(:diagonal) }.to raise_error(ArgumentError, /direction/)
  end
end

RSpec.describe Ratatui::Widgets::Sparkline do
  it "renders data into a buffer" do
    sparkline = described_class.new.data([0, 2, 4, 8]).max(8)
    buffer = Ratatui::Buffer.empty(Ratatui::Rect.new(0, 0, 4, 1))
    sparkline.render(Ratatui::Rect.new(0, 0, 4, 1), buffer)
    expect(any_nonblank?(buffer, 4, 1)).to be(true)
  end

  it "supports direction and absent value symbol" do
    sparkline = described_class.new.data([1, 2]).direction(:right_to_left).absent_value_symbol("x")
    expect(sparkline).to be_a(described_class)
  end

  it "renders through a frame" do
    terminal = Ratatui::Terminal.test(4, 1)
    terminal.draw { |frame| frame.render_widget(described_class.new.data([1, 2, 3, 4]), frame.area) }
    expect(any_nonblank?(terminal.buffer, 4, 1)).to be(true)
  end
end
