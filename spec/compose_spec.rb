# frozen_string_literal: true

require "spec_helper"

RSpec.describe "direct text inputs" do
  let(:style) { Ratatui::Style.new.fg(:red) }
  let(:span) { Ratatui::Span.styled("한글", style) }

  it "combines strings and styled spans without retaining mutable strings" do
    value = +"⭐"
    line = Ratatui::Line.new([value, span])
    value.clear
    expect(line.to_s).to eq("⭐한글")
    expect(line.spans.last.style).to eq(style)
    expect { Ratatui::Line.new([nil]) }.to raise_error(TypeError)
  end

  it "combines strings, spans and lines with the same rendering as wrapped inputs" do
    value = +"⭐"
    last = Ratatui::Line.styled("last", style)
    direct = Ratatui::Text.new([value, span, last])
    value.clear
    wrapped = Ratatui::Text.new([Ratatui::Line.raw("⭐"), Ratatui::Line.new([span]), last])
    area = Ratatui::Rect.new(0, 0, 10, 3)
    cells = [direct, wrapped].map do |text|
      buffer = Ratatui::Buffer.empty(area)
      Ratatui::Widgets::Paragraph.new(text).render(area, buffer)
      buffer.content.map { |cell| [cell.symbol, cell.style] }
    end
    expect(cells.first).to eq(cells.last)
    expect { Ratatui::Text.new([Object.new]) }.to raise_error(TypeError)
  end
end
