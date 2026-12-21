# frozen_string_literal: true

require "spec_helper"

def any_nonblank?(buffer, width, height)
  (0...height).any? { |y| (0...width).any? { |x| buffer.cell(x, y).symbol != " " } }
end

RSpec.describe Ratatui::Widgets::Chart do
  let(:dataset) do
    Ratatui::Widgets::Dataset.new
                             .name("series")
                             .data([[0.0, 0.0], [1.0, 1.0], [2.0, 4.0]])
                             .marker(:braille)
                             .graph_type(:line)
                             .style(Ratatui::Style.new.fg(:green))
  end

  let(:x_axis) { Ratatui::Widgets::Axis.new.title("x").bounds(0.0, 2.0).labels(%w[0 2]) }
  let(:y_axis) { Ratatui::Widgets::Axis.new.title("y").bounds(0.0, 4.0) }

  it "renders datasets into a buffer" do
    chart = described_class.new([dataset]).x_axis(x_axis).y_axis(y_axis)
    buffer = Ratatui::Buffer.empty(Ratatui::Rect.new(0, 0, 20, 10))
    chart.render(Ratatui::Rect.new(0, 0, 20, 10), buffer)
    expect(any_nonblank?(buffer, 20, 10)).to be(true)
  end

  it "renders through a frame with a legend position" do
    chart = described_class.new([dataset]).x_axis(x_axis).y_axis(y_axis).legend_position(:top_right)
    terminal = Ratatui::Terminal.test(20, 10)
    terminal.draw { |frame| frame.render_widget(chart, frame.area) }
    expect(any_nonblank?(terminal.buffer, 20, 10)).to be(true)
  end

  it "rejects an unknown graph type" do
    expect { Ratatui::Widgets::Dataset.new.graph_type(:spiral) }.to raise_error(ArgumentError, /graph type/)
  end

  it "rejects an unknown marker" do
    expect { Ratatui::Widgets::Dataset.new.marker(:star) }.to raise_error(ArgumentError, /marker/)
  end
end
