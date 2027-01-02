# frozen_string_literal: true

# allium: docs/requirements/extension-hotpaths.allium default widget-redraw
RSpec.describe "Ratatui::Interact::TreeView redraw" do
  let(:tree) do
    Ratatui::Interact::TreeView.new(
      Array.new(50) { |i| { label: "n#{i}", children: Array.new(50) { |j| { label: "l#{i}.#{j}" } } } }
    )
  end

  def press(key) = tree.handle_key({ type: :key, key: key })

  it "does not walk the open tree for a render or a move" do
    50.times { press(:right) && 51.times { press(:down) } }
    expect(tree.visible_labels.length).to eq(2550)
    buffer = Ratatui::Buffer.empty(Ratatui::Rect.new(0, 0, 30, 10))
    tree.render(buffer, buffer.area)
    before = GC.stat(:total_allocated_objects)
    press(:up)
    tree.render(buffer, buffer.area)
    expect(GC.stat(:total_allocated_objects) - before).to be < 200
  end

  it "shows a branch that was opened, closed and opened again" do
    press(:right)
    expect(tree.visible_labels.first(3)).to eq(%w[n0 l0.0 l0.1])
    press(:left)
    expect(tree.visible_labels.first(2)).to eq(%w[n0 n1])
    press(:right)
    press(:down)
    expect(tree.selected_label).to eq("l0.0")
    tree.visible_labels.clear
    expect(tree.visible_labels.length).to eq(100)
  end
end
