# frozen_string_literal: true
require "spec_helper"

RSpec.describe "Selection controls" do
  def key(value)
    { type: :key, key: value, kind: :press, modifiers: [] }
  end

  it "navigates a Select without passing its bounds and activates an item" do
    choices = []
    control = Ratatui::Interact::Select.new(%w[one two]) { |item| choices << item }
    3.times { control.handle_key(key(:down)) }
    expect(control.selected).to eq(1)
    control.handle_key(key(:enter))
    expect(choices).to eq(["two"])
    3.times { control.handle_key(key(:up)) }
    expect(control.selected).to eq(0)
  end

  it "does not activate an empty ListPicker" do
    control = Ratatui::Interact::ListPicker.new([]) { raise "unexpected" }
    expect(control.selected).to be_nil
    expect(control.handle_key(key(:enter))).to be(false)
  end

  it "routes list keys through the public Router" do
    control = Ratatui::Interact::ListPicker.new(%w[a b c])
    router = Ratatui::Interact::Router.new
    router.focus.register(control)
    router.handle(key(:down))
    expect(control.selected).to eq(1)
    target = Ratatui::Buffer.filled(Ratatui::Rect.new(0, 0, 8, 4), Ratatui::Cell.new("#"))
    control.render(target, Ratatui::Rect.new(1, 1, 4, 2))
    expect(target.cell(1, 2).symbol).to eq(">")
    expect(target.cell(0, 2).symbol).to eq("#")
  end

  it "shows descendants only while the tree branch is expanded" do
    tree = Ratatui::Interact::TreeView.new([{ label: "root", children: [{ label: "child" }] }])
    expect(tree.visible_labels).to eq(["root"])
    tree.handle_key(key(:right))
    expect(tree.visible_labels).to eq(["root", "child"])
    tree.handle_key(key(:down))
    expect(tree.selected_label).to eq("child")
    tree.handle_key(key(:up))
    tree.handle_key(key(:left))
    expect(tree.visible_labels).to eq(["root"])
  end

  it "renders tree state through a real Frame" do
    tree = Ratatui::Interact::TreeView.new([{ label: "root", children: [] }])
    terminal = Ratatui::Terminal.test(12, 2)
    terminal.draw { |frame| tree.render(frame, frame.area) }
    expect(terminal.line(0)).to include("root")
  end
end
