# frozen_string_literal: true

require "spec_helper"

# Render a widget into a fresh buffer and return the concatenated symbols of row y.
def row_text(buffer, y, width)
  (0...width).map { |x| buffer.cell(x, y).symbol }.join
end

RSpec.describe Ratatui::Widgets::Paragraph do
  it "renders text into a buffer" do
    buffer = Ratatui::Buffer.empty(Ratatui::Rect.new(0, 0, 5, 1))
    described_class.new("hi").render(Ratatui::Rect.new(0, 0, 5, 1), buffer)
    expect(row_text(buffer, 0, 5)).to eq("hi   ")
  end

  it "accepts a Text/Line and styling builders" do
    para = described_class.new(Ratatui::Line.raw("x"))
                          .style(Ratatui::Style.new.fg(:red))
                          .centered
                          .wrap(true)
                          .scroll(0, 0)
    buffer = Ratatui::Buffer.empty(Ratatui::Rect.new(0, 0, 3, 1))
    para.render(Ratatui::Rect.new(0, 0, 3, 1), buffer)
    expect(buffer.cell(1, 0).symbol).to eq("x")
  end
end

RSpec.describe Ratatui::Widgets::Block do
  it "draws borders into a buffer" do
    buffer = Ratatui::Buffer.empty(Ratatui::Rect.new(0, 0, 3, 3))
    described_class.new.borders(:all).render(Ratatui::Rect.new(0, 0, 3, 3), buffer)
    expect(buffer.cell(0, 0).symbol).to eq("┌")
    expect(buffer.cell(2, 2).symbol).to eq("┘")
  end

  it "supports rounded border type and a title" do
    buffer = Ratatui::Buffer.empty(Ratatui::Rect.new(0, 0, 6, 3))
    block = described_class.bordered.border_type(:rounded).title("hi")
    block.render(Ratatui::Rect.new(0, 0, 6, 3), buffer)
    expect(buffer.cell(0, 0).symbol).to eq("╭")
    expect(row_text(buffer, 0, 6)).to include("hi")
  end

  it "computes its inner area" do
    inner = described_class.new.borders(:all).inner(Ratatui::Rect.new(0, 0, 10, 10))
    expect(inner).to eq(Ratatui::Rect.new(1, 1, 8, 8))
  end

  it "rejects unknown border symbols" do
    expect { described_class.new.borders(:diagonal) }.to raise_error(ArgumentError, /border/)
  end
end

RSpec.describe Ratatui::Terminal do
  it "draws via a test backend and exposes the rendered buffer" do
    terminal = described_class.test(10, 3)
    terminal.draw do |frame|
      expect(frame.area).to eq(Ratatui::Rect.new(0, 0, 10, 3))
      frame.render_widget(Ratatui::Widgets::Paragraph.new("hello"), frame.area)
    end
    expect(row_text(terminal.buffer, 0, 5)).to eq("hello")
  end

  it "reports its size" do
    expect(described_class.test(20, 8).size).to eq(Ratatui::Size.new(20, 8))
  end

  it "raises when a frame is used after its draw block" do
    terminal = described_class.test(5, 2)
    escaped = nil
    terminal.draw { |frame| escaped = frame }
    expect { escaped.area }.to raise_error(/draw block/)
  end

  it "is idempotently closeable" do
    terminal = described_class.test(5, 2)
    terminal.close
    terminal.close
    expect(terminal.closed?).to be(true)
  end
end
