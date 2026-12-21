# frozen_string_literal: true

require "spec_helper"

RSpec.describe "Frame widget dispatch" do
  it "does not allocate temporary type errors for each unrelated widget" do
    terminal = Ratatui::Terminal.test(12, 2)
    counts = []
    terminal.draw do |frame|
      area = frame.area
      ["Hello", Ratatui::Span.raw("Hello"), Ratatui::Widgets::Paragraph.new("Hello")].each do |widget|
        render = -> { frame.render_widget(widget, area) }
        10.times { render.call }
        before = GC.stat(:total_allocated_objects)
        100.times { render.call }
        counts << GC.stat(:total_allocated_objects) - before
      end
    end
    expect(terminal.lines.first.rstrip).to eq("Hello")
    expect(counts).to all(be < 300)
  ensure
    terminal&.close
  end

  it "preserves implicit string coercion and rejects unrelated inputs" do
    terminal = Ratatui::Terminal.test(12, 2)
    label = Object.new
    def label.to_str
      "label"
    end
    terminal.draw { |frame| frame.render_widget(label, frame.area) }
    expect(terminal.lines.first.rstrip).to eq("label")
    expect { terminal.draw { |frame| frame.render_widget(123, frame.area) } }.to raise_error(TypeError)
  ensure
    terminal&.close
  end
end
