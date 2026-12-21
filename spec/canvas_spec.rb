# frozen_string_literal: true

require "spec_helper"

def any_nonblank?(buffer, width, height)
  (0...height).any? { |y| (0...width).any? { |x| buffer.cell(x, y).symbol != " " } }
end

RSpec.describe Ratatui::Widgets::Canvas do
  it "renders shapes into a buffer" do
    shapes = [
      Ratatui::Widgets::Shape.line(0.0, 0.0, 10.0, 10.0, :red),
      Ratatui::Widgets::Shape.rectangle(1.0, 1.0, 4.0, 4.0, :green),
      Ratatui::Widgets::Shape.circle(5.0, 5.0, 2.0, :blue),
      Ratatui::Widgets::Shape.points([[1.0, 1.0], [2.0, 2.0]], :white),
    ]
    canvas = described_class.new
                            .x_bounds(0.0, 10.0)
                            .y_bounds(0.0, 10.0)
                            .marker(:braille)
                            .shapes(shapes)
    buffer = Ratatui::Buffer.empty(Ratatui::Rect.new(0, 0, 20, 10))
    canvas.render(Ratatui::Rect.new(0, 0, 20, 10), buffer)
    expect(any_nonblank?(buffer, 20, 10)).to be(true)
  end

  it "renders through a frame" do
    canvas = described_class.new
                            .x_bounds(0.0, 10.0)
                            .y_bounds(0.0, 10.0)
                            .shapes([Ratatui::Widgets::Shape.line(0.0, 0.0, 10.0, 10.0, :red)])
    terminal = Ratatui::Terminal.test(20, 10)
    terminal.draw { |frame| frame.render_widget(canvas, frame.area) }
    expect(any_nonblank?(terminal.buffer, 20, 10)).to be(true)
  end

  it "rejects an unknown marker" do
    expect { described_class.new.marker(:sparkle) }.to raise_error(ArgumentError, /marker/)
  end
end
