# frozen_string_literal: true

require "ratatui"
require "digest"

kind, mode = ARGV
abort "usage: collections.rb list|table wrapped|direct" unless %w[list table].include?(kind) && %w[wrapped direct].include?(mode)
widgets = Ratatui::Widgets
items = Array.new(10_000) { |i| "row-#{i}" }
rows = items.map { |name| [name, "서울"] } if kind == "table"
widths = [Ratatui::Constraint.length(14), Ratatui::Constraint.length(10)]
state = kind == "list" ? widgets::ListState.new : widgets::TableState.new
area = Ratatui::Rect.new(0, 0, 30, 8)
buffer = Ratatui::Buffer.empty(area)
GC.start
before = GC.stat(:total_allocated_objects)
start = Process.clock_gettime(Process::CLOCK_MONOTONIC)
widget = if kind == "list"
           widgets::List.new(mode == "direct" ? items : items.map { |name| widgets::ListItem.new(name) })
         else
           widgets::Table.new(mode == "direct" ? rows : rows.map { |cells| widgets::Row.new(cells) }, widths)
         end
elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - start
objects = GC.stat(:total_allocated_objects) - before
digest = Digest::SHA256.new
[0, 7, 8, 250, 9999, 2].each do |index|
  state.select(index)
  buffer.reset
  widget.render_stateful(area, buffer, state)
  lines = buffer.lines
  abort "selection not visible: #{index}" unless lines.any? { |line| line.split.first == items[index] }
  digest.update(lines.join("\n"))
end
puts format("%s %s %.3f ms %d objects %s", kind, mode, elapsed * 1000, objects, digest.hexdigest)

# These rows have height one, without borders, headers or margins.
jumps = [0, 9999] * 50
[0, 9999, 0].each do |index|
  state.select(index)
  buffer.reset
  widget.render_stateful(area, buffer, state)
  expected = buffer.lines
  state.offset = [index - 7, 0].max
  buffer.reset
  widget.render_stateful(area, buffer, state)
  abort "viewport mismatch" unless buffer.lines == expected
end
{ step: (0...100).to_a, jump: jumps, positioned: jumps }.each do |label, indices|
  samples = 7.times.map do
    start = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    indices.each do |index|
      buffer.reset
      state.select(index)
      state.offset = [index - 7, 0].max if label == :positioned
      widget.render_stateful(area, buffer, state)
    end
    Process.clock_gettime(Process::CLOCK_MONOTONIC) - start
  end
  abort "wrong selection" unless state.selected == indices.last
  puts format("%s %s 100 redraws: %.3f ms", kind, label, samples.sort[3] * 1000)
end
