# frozen_string_literal: true

require "spec_helper"

def any_nonblank?(buffer, width, height)
  (0...height).any? { |y| (0...width).any? { |x| buffer.cell(x, y).symbol != " " } }
end

RSpec.describe Ratatui::Widgets::Fill do
  it "fills an area with a symbol" do
    buffer = Ratatui::Buffer.empty(Ratatui::Rect.new(0, 0, 3, 2))
    described_class.new("#").style(Ratatui::Style.new.fg(:red)).render(Ratatui::Rect.new(0, 0, 3, 2), buffer)
    expect(buffer.cell(0, 0).symbol).to eq("#")
    expect(buffer.cell(2, 1).symbol).to eq("#")
  end
end

RSpec.describe Ratatui::Widgets::Logo do
  it "renders the logo at a given size" do
    buffer = Ratatui::Buffer.empty(Ratatui::Rect.new(0, 0, 30, 2))
    described_class.new(:tiny).render(Ratatui::Rect.new(0, 0, 30, 2), buffer)
    expect(any_nonblank?(buffer, 30, 2)).to be(true)
  end

  it "offers tiny/small shortcuts and rejects unknown size" do
    expect(described_class.small).to be_a(described_class)
    expect { described_class.new(:huge) }.to raise_error(ArgumentError, /logo size/)
  end
end

RSpec.describe Ratatui::Widgets::Mascot do
  it "renders and accepts an eye color" do
    buffer = Ratatui::Buffer.empty(Ratatui::Rect.new(0, 0, 30, 16))
    described_class.new.set_eye(:red).render(Ratatui::Rect.new(0, 0, 30, 16), buffer)
    expect(any_nonblank?(buffer, 30, 16)).to be(true)
  end
end

RSpec.describe "Block shadow and merge_borders" do
  it "applies a shadow" do
    block = Ratatui::Widgets::Block.bordered.shadow(
      Ratatui::Widgets::Shadow.dark_shade.offset(1, 1)
    )
    buffer = Ratatui::Buffer.empty(Ratatui::Rect.new(0, 0, 8, 5))
    block.render(Ratatui::Rect.new(0, 0, 6, 3), buffer)
    expect(any_nonblank?(buffer, 8, 5)).to be(true)
  end

  it "accepts a merge strategy" do
    block = Ratatui::Widgets::Block.bordered.merge_borders(:exact)
    expect(block).to be_a(Ratatui::Widgets::Block)
    expect { Ratatui::Widgets::Block.new.merge_borders(:nope) }.to raise_error(ArgumentError, /merge/)
  end
end

RSpec.describe "Table extras" do
  it "supports highlight_spacing, flex and column navigation" do
    rows = [Ratatui::Widgets::Row.new(%w[a b]), Ratatui::Widgets::Row.new(%w[c d])]
    widths = [Ratatui::Constraint.length(1), Ratatui::Constraint.length(1)]
    table = Ratatui::Widgets::Table.new(rows, widths).highlight_spacing(:always).flex(:start)
    expect(table).to be_a(Ratatui::Widgets::Table)

    state = Ratatui::Widgets::TableState.new
    state.select_first_column
    state.select_next_column
    expect(state.selected_column).to eq(1)
  end
end

RSpec.describe "Scrollbar/Sparkline extras" do
  it "reads scrollbar state position" do
    state = Ratatui::Widgets::ScrollbarState.new(10)
    state.position(4)
    expect(state.get_position).to eq(4)
  end

  it "styles absent sparkline values" do
    sparkline = Ratatui::Widgets::Sparkline.new
                  .data([1, 2])
                  .absent_value_symbol("-")
                  .absent_value_style(Ratatui::Style.new.fg(:dark_gray))
    expect(sparkline).to be_a(Ratatui::Widgets::Sparkline)
  end
end
