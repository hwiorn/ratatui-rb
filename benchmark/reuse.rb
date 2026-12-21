# frozen_string_literal: true

require "benchmark"
require "digest"
require "ratatui"
require_relative "../examples/example_helper"

def measure(name, &operation)
  operation.call
  times = 7.times.map { Benchmark.realtime { 100.times(&operation) } }
  puts format("%s: %.3f ms", name, times.sort[3] * 1000)
end

widgets = Ratatui::Widgets
area = Ratatui::Rect.new(0, 0, 80, 24)
buffer = Ratatui::Buffer.empty(area)
items = Array.new(1000) { |i| "item #{i}" }
list = widgets::List.new(items.map { |s| widgets::ListItem.new(s) })
table = widgets::Table.new(items.map { |s| widgets::Row.new([s]) }, [Ratatui::Constraint.length(24)])
paragraph = widgets::Paragraph.new(items.join("\n"))
{ list: list, table: table, paragraph: paragraph }.each do |name, widget|
  buffer.reset
  measure(name) { widget.render(area, buffer) }
  abort "wrong first row" unless buffer.lines.first.rstrip == items.first
  puts Digest::SHA256.hexdigest(buffer.lines.join("\n"))
end
# The original ExampleHelper.buffer_to_s(buffer, 80, 24) read each cell.
per_cell = lambda do
  24.times.map do |y|
    80.times.map { |x| buffer.cell(x, y)&.symbol || " " }.join.rstrip
  end.join("\n")
end
abort "snapshot mismatch" unless ExampleHelper.buffer_to_s(buffer) == per_cell.call
measure("per-cell snapshot") { per_cell.call }
measure("batch snapshot") { ExampleHelper.buffer_to_s(buffer) }
