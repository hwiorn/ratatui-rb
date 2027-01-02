# frozen_string_literal: true
require "spec_helper"

# allium: docs/requirements/extension-hotpaths.allium default scroll-equivalence
RSpec.describe "ScrollView" do
  def build_view
    view = Ratatui::Widgets::ScrollView.new(6, 3)
    view.buffer.set_string(0, 0, "abcdef", Ratatui::Style.new.fg(:red))
    view.buffer.set_string(0, 1, "ghijkl", Ratatui::Style.new)
    view.buffer.set_string(0, 2, "mnopqr", Ratatui::Style.new)
    view
  end

  it "copies content and styles through the public entrypoint" do
    view = build_view
    target = Ratatui::Buffer.empty(Ratatui::Rect.new(0, 0, 3, 2))
    view.render(target, target.area)
    expect(target.lines).to eq(["abc", "ghi"])
    expect(target.cell(0, 0).style.fg).to eq(Ratatui::Color.named(:red))
  end

  it "scrolls both axes" do
    target = Ratatui::Buffer.empty(Ratatui::Rect.new(0, 0, 3, 2))
    state = Ratatui::Widgets::ScrollViewState.new(x: 2, y: 1)
    build_view.render(target, target.area, state)
    expect(target.lines).to eq(["ijk", "opq"])
  end

  it "clamps offsets to the content and the viewport" do
    target = Ratatui::Buffer.empty(Ratatui::Rect.new(0, 0, 3, 2))
    state = Ratatui::Widgets::ScrollViewState.new(x: 99, y: 99)
    build_view.render(target, target.area, state)
    expect([state.x, state.y]).to eq([3, 1])
    expect(target.lines).to eq(["jkl", "pqr"])
    state.x = -1
    state.y = -2
    build_view.render(target, target.area, state)
    expect([state.x, state.y]).to eq([0, 0])
  end

  it "preserves all cells outside a nonzero-origin viewport" do
    target = Ratatui::Buffer.filled(Ratatui::Rect.new(0, 0, 8, 5), Ratatui::Cell.new("#"))
    area = Ratatui::Rect.new(2, 1, 3, 2)
    build_view.render(target, area)
    expect(target.lines).to eq(["########", "##abc###", "##ghi###", "########", "########"])
  end

  it "does not write into empty viewports" do
    target = Ratatui::Buffer.filled(Ratatui::Rect.new(0, 0, 2, 2), Ratatui::Cell.new("#"))
    view = build_view
    view.render(target, Ratatui::Rect.new(0, 0, 0, 1))
    view.render(target, Ratatui::Rect.new(0, 0, 1, 0))
    expect(target.lines).to eq(["##", "##"])
  end

  it "leaves cells beyond smaller content alone" do
    view = Ratatui::Widgets::ScrollView.new(1, 1)
    view.buffer.set_cell(0, 0, Ratatui::Cell.new("x"))
    target = Ratatui::Buffer.filled(Ratatui::Rect.new(0, 0, 3, 2), Ratatui::Cell.new("#"))
    view.render(target, target.area)
    expect(target.lines).to eq(["x##", "###"])
  end

  it "rejects dimensions that cannot contain a cell" do
    [[0, 1], [1, 0], [-1, 1]].each do |width, height|
      expect { Ratatui::Widgets::ScrollView.new(width, height) }.to raise_error(ArgumentError)
    end
  end

  it "renders through a real frame" do
    terminal = Ratatui::Terminal.test(3, 2)
    terminal.draw { |frame| build_view.render(frame, frame.area) }
    expect(terminal.line(0)).to eq("abc")
    expect(terminal.line(1)).to eq("ghi")
  end
  it "does not copy half a wide glyph at either viewport edge" do
    view = Ratatui::Widgets::ScrollView.new(4, 1)
    view.buffer.set_string(0, 0, "界ab", Ratatui::Style.new)
    target = Ratatui::Buffer.filled(Ratatui::Rect.new(0, 0, 4, 1), Ratatui::Cell.new("#"))
    view.render(target, Ratatui::Rect.new(1, 0, 1, 1))
    expect(target.cell(1, 0).symbol).to eq(" ")
    expect(target.cell(2, 0).symbol).to eq("#")
    state = Ratatui::Widgets::ScrollViewState.new(x: 1)
    view.render(target, Ratatui::Rect.new(1, 0, 2, 1), state)
    expect(target.cell(1, 0).symbol).to eq(" ")
    expect(target.cell(2, 0).symbol).to eq("a")
  end
  it "clips to target bounds while preserving source coordinates" do
    view = Ratatui::Widgets::ScrollView.new(3, 1)
    view.buffer.set_string(0, 0, "abc", Ratatui::Style.new)
    target = Ratatui::Buffer.filled(Ratatui::Rect.new(0, 0, 3, 1), Ratatui::Cell.new("#"))
    view.render(target, Ratatui::Rect.new(2, 0, 3, 1))
    expect(target.lines).to eq(["##a"])
    terminal = Ratatui::Terminal.test(3, 1)
    terminal.draw { |frame| view.render(frame, Ratatui::Rect.new(2, 0, 3, 1)) }
    expect(terminal.line(0)).to eq("  a")
  end
  # allium: default/scroll-state
  it "rejects noninteger scroll offsets without replacing valid state" do
    [nil, 1.5, "1"].each do |bad|
      expect { Ratatui::Widgets::ScrollViewState.new(x: bad) }.to raise_error(ArgumentError)
      expect { Ratatui::Widgets::ScrollViewState.new(y: bad) }.to raise_error(ArgumentError)
      state = Ratatui::Widgets::ScrollViewState.new(x: 2, y: 3)
      expect { state.x = bad }.to raise_error(ArgumentError)
      expect { state.y = bad }.to raise_error(ArgumentError)
      expect([state.x, state.y]).to eq([2, 3])
    end
  end

  it "clips vertically to target bounds without moving source rows" do
    view = Ratatui::Widgets::ScrollView.new(2, 3)
    3.times { |y| view.buffer.set_string(0, y, y.to_s * 2, Ratatui::Style.new) }
    target = Ratatui::Buffer.filled(Ratatui::Rect.new(0, 1, 2, 2), Ratatui::Cell.new("#"))
    view.render(target, Ratatui::Rect.new(0, 0, 2, 3))
    expect(target.lines).to eq(["11", "22"])
  end

end
