# frozen_string_literal: true

require "spec_helper"

def any_nonblank?(buffer, width, height)
  (0...height).any? { |y| (0...width).any? { |x| buffer.cell(x, y).symbol != " " } }
end

RSpec.describe Ratatui::Widgets::Calendar do
  it "renders a month into a buffer" do
    calendar = described_class.new(2026, 6, 15)
                              .show_month_header(Ratatui::Style.new.fg(:yellow))
                              .show_weekdays_header(Ratatui::Style.new.fg(:cyan))
    buffer = Ratatui::Buffer.empty(Ratatui::Rect.new(0, 0, 24, 9))
    calendar.render(Ratatui::Rect.new(0, 0, 24, 9), buffer)
    expect(any_nonblank?(buffer, 24, 9)).to be(true)
  end

  it "highlights an event day and renders through a frame" do
    calendar = described_class.new(2026, 6, 1)
                              .add_event(2026, 6, 15, Ratatui::Style.new.bg(:red))
    terminal = Ratatui::Terminal.test(24, 9)
    terminal.draw { |frame| frame.render_widget(calendar, frame.area) }
    expect(any_nonblank?(terminal.buffer, 24, 9)).to be(true)
  end

  it "rejects an invalid month" do
    expect { described_class.new(2026, 13, 1) }.to raise_error(ArgumentError, /month/)
  end

  it "rejects an invalid day" do
    expect { described_class.new(2026, 2, 30) }.to raise_error(ArgumentError, /date/)
  end
end
