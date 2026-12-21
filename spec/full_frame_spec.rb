# frozen_string_literal: true

require "spec_helper"

RSpec.describe "Frame#render_full" do
  let(:terminal) { Ratatui::Terminal.test(12, 2) }

  after { terminal.close }

  it "uses the current frame without creating a Ruby area per render" do
    widget = Ratatui::Widgets::Fill.new("#")
    terminal.draw do |frame|
      frame.render_full(widget)
      before = GC.stat(:total_allocated_objects)
      100.times { frame.render_full(widget) }
      expect(GC.stat(:total_allocated_objects) - before).to be < 20
    end
    expect(terminal.lines).to eq(["#" * 12] * 2)
  end

  it "scrolls a stateful list and updates its offset" do
    list = Ratatui::Widgets::List.new(%w[a b c])
    state = Ratatui::Widgets::ListState.new
    state.select(2)
    terminal.draw { |frame| frame.render_full(list, state) }
    expect(terminal.lines.map(&:strip)).to eq(%w[b c])
    expect(state.offset).to eq(1)
  end

  it "rejects wrong arguments, invalid states and expired frames" do
    escaped = nil
    terminal.draw do |frame|
      escaped = frame
      expect { frame.render_full }.to raise_error(ArgumentError)
      expect { frame.render_full("x", nil, nil) }.to raise_error(ArgumentError)
      expect { frame.render_full(Ratatui::Widgets::List.new([]), nil) }.to raise_error(TypeError)
    end
    expect { escaped.render_full("x") }.to raise_error(RuntimeError, /draw block/)
  end
end
