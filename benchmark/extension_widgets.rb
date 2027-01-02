# frozen_string_literal: true

# One render of each extension widget into an 80x24 buffer.
require "ratatui"
require "ratatui/tui_widgets"
require "ratatui/interact"
require "ratatui/spinner"

def measure(name)
  yield
  started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
  yield
  count = (0.05 / (Process.clock_gettime(Process::CLOCK_MONOTONIC) - started)).clamp(3, 2000).to_i
  samples = Array.new(5) do
    GC.start
    allocated = GC.stat(:total_allocated_objects)
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    count.times { yield }
    [(Process.clock_gettime(Process::CLOCK_MONOTONIC) - started) * 1_000_000 / count,
     (GC.stat(:total_allocated_objects) - allocated).fdiv(count)]
  end
  puts format("%-26s %9.1f us %9.1f alloc", name, samples.map(&:first).sort[2], samples.map(&:last).sort[2])
end

W = Ratatui::Widgets
I = Ratatui::Interact
area = Ratatui::Rect.new(0, 0, 80, 24)
buffer = Ratatui::Buffer.empty(area)
%i[full quadrant sextant].each do |size|
  text = W::BigText.new("Hello 42", pixel_size: size, style: Ratatui::Style.new.fg(:red))
  measure("big_text #{size}") { text.render(buffer, area) }
end
widgets = {
  "box_char" => W::BoxChar.new("A"),
  "card" => W::Card.new(rank: :ace, suit: :spades),
  "equalizer 40 bands" => W::Equalizer.new(bands: Array.new(40) { |i| (i % 10 + 1) / 10.0 }),
  "popup ascii" => W::Popup.new(Array.new(15) { |i| "line #{i} " + "abc " * 10 }.join("\n")),
  "popup korean" => W::Popup.new(Array.new(15) { |i| "#{i} " + "한글 " * 10 }.join("\n")),
  "qr half blocks" => W::QRCode.new("https://github.com/hwiorn"),
  "text_prompt" => W::TextPrompt.new("Name", value: "abc 한글 " * 5),
  "spinner" => Ratatui::Spinner.new,
  "button" => I::Button.new("Save"),
  "list_picker 10000" => I::ListPicker.new(Array.new(10_000) { |i| "item #{i}" })
}
widgets.each { |name, widget| measure(name) { widget.render(buffer, area) } }
nodes = Array.new(100) { |i| { label: "node #{i}", children: Array.new(100) { |j| { label: "leaf #{j}", children: [] } } } }
tree = I::TreeView.new(nodes)
measure("tree closed 100") { tree.render(buffer, area) }
press = ->(key) { tree.handle_key({ type: :key, key: key, modifiers: [], kind: :press }) }
100.times { press.(:right); 101.times { press.(:down) } }
measure("tree open 10100") { tree.render(buffer, area) }
