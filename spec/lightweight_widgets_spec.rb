# frozen_string_literal: true

require "spec_helper"

RSpec.describe "lightweight widgets" do
  let(:w) { Ratatui::Widgets }
  let(:area) { Ratatui::Rect.new(0, 0, 32, 6) }

  def snapshot(widget)
    buffer = Ratatui::Buffer.empty(area)
    widget.render(area, buffer)
    buffer.content.map { |cell| [cell.symbol, cell.style] }
  end

  it "accepts mixed integers and styled bars in charts and groups" do
    styled = w::Bar.new(4).style(Ratatui::Style.new.fg(:red))
    build = ->(n) { w::BarChart.new([n, styled]).data(w::BarGroup.new([styled, n])) }
    expect(snapshot(build.call(7))).to eq(snapshot(build.call(w::Bar.new(7))))
    expect { w::BarGroup.new([nil]) }.to raise_error(TypeError)
    expect { w::BarChart.new([-1]) }.to raise_error(RangeError)
  end

  it "keeps selections independent across direct, configured and frame rendering" do
    base = w::Tabs.new(%w[first second]).highlight_style(Ratatui::Style.new.bg(:red))
    original = snapshot(base)
    second = base.select(1)
    selected = snapshot(second)
    expect(selected).not_to eq(original)
    expect(snapshot(second.select(nil))).not_to eq(selected)
    expect(snapshot(base)).to eq(original)
    expect(snapshot(second.style(Ratatui::Style.new))).to eq(selected)
    terminal = Ratatui::Terminal.test(32, 6)
    terminal.draw { |f| f.render_full(second) }
    expect(terminal.buffer.content.map { |c| [c.symbol, c.style] }).to eq(selected)
    expect(snapshot(base)).to eq(original)
  ensure
    terminal&.close
  end
end
