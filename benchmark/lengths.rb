# frozen_string_literal: true

require "ratatui"

lengths = Array.new(64) { |i| 1 + i % 8 }
rows = []
builders = {
  horizontal: ->(sizes) { Ratatui::Layout.horizontal(sizes) },
  vertical: ->(sizes) { Ratatui::Layout.vertical(sizes) },
  table: ->(sizes) { Ratatui::Widgets::Table.new(rows, sizes) }
}
builders.each do |name, build|
  %i[wrapped direct].each do |mode|
    work = lambda do
      build.call(mode == :direct ? lengths : lengths.map { |n| Ratatui::Constraint.length(n) })
    end
    20.times { work.call }
    times, counts = Array.new(11) do
      before = GC.stat(:total_allocated_objects)
      start = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      500.times { work.call }
      elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - start
      [elapsed * 2000, (GC.stat(:total_allocated_objects) - before).fdiv(500)]
    end.transpose
    puts format("%s %s %.3f %.2f", name, mode, times.sort[5], counts.sort[5])
  end
end
