# frozen_string_literal: true

require "ratatui"

def measure(name)
  50.times { yield }
  times, counts = Array.new(9) do
    before = GC.stat(:total_allocated_objects)
    start = Process.clock_gettime(Process::CLOCK_MONOTONIC, :nanosecond)
    1000.times { yield }
    elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC, :nanosecond) - start
    [elapsed.fdiv(1000), (GC.stat(:total_allocated_objects) - before).fdiv(1000)]
  end.transpose
  puts format("%s %.1f %.2f", name, times.sort[4], counts.sort[4])
end

w = Ratatui::Widgets
base = Ratatui::Style.new
mods = %i[bold italic]
edges = %i[top left]
block = w::Block.new
cell = Ratatui::Cell.new("x")
canvas = w::Canvas.new
color = Ratatui::Color.rgb(18, 52, 86)
measure("native") { base.fg(color) }
measure("symbol") { base.fg(:red) }
measure("hex") { base.bg("#123456") }
measure("modifiers") { base.add_modifier(mods) }
measure("borders") { block.borders(edges) }
measure("Cell") { cell.set_fg(:red) }
measure("Shape") { w::Shape.circle(1.0, 1.0, 1.0, :red) }
measure("Canvas") { canvas.background_color(:red) }

elements = [
  block, w::Shadow.overlay, w::Fill.new("#"), w::Paragraph.new("x"),
  w::ListItem.new("x"), w::List.new(["x"]), w::Tabs.new(["x"]),
  w::Row.new(["x"]), w::Table.new([["x"]], [Ratatui::Constraint.length(1)]),
  w::Gauge.new, w::LineGauge.new, w::Scrollbar.new(:vertical_right),
  w::Bar.new(1), w::BarChart.new([w::Bar.new(1)]), w::Sparkline.new,
  w::Axis.new, w::Dataset.new, w::Chart.new([]),
  Ratatui::Span.raw("x"), Ratatui::Line.raw("x"), Ratatui::Text.raw("x"),
  w::Calendar.new(2026, 6, 1)
]
elements.each do |element|
  setter = if element.respond_to?(:set_style)
             :set_style
           elsif element.respond_to?(:default_style)
             :default_style
           else
             :style
           end
  measure(element.class.name) do
    element.public_send(setter, base.fg(:red).bg("#123456").add_modifier(mods))
  end
end
