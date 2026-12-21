# frozen_string_literal: true

require "ratatui"
require "digest"

w = Ratatui::Widgets
points = Array.new(100_000) { |i| [i.to_f, (i % 97).to_f] }
case ARGV.fetch(0, "chart")
when "chart", "series"
  size = ARGV.first == "series" ? 100 : points.size
  datasets = points.each_slice(size).with_index.map do |slice, i|
    dataset = w::Dataset.new.data(slice).marker(:dot)
    size == points.size ? dataset : dataset.name("series #{i}")
  end
  chart = w::Chart.new(datasets).y_axis(w::Axis.new.bounds(0.0, 97.0))
  axes = Array.new(64) { |i| w::Axis.new.bounds(i.to_f, i + 100.0) }
  build = -> { axes.map { |axis| chart.x_axis(axis) } }
when "canvas"
  canvas = w::Canvas.new.y_bounds(0.0, 97.0).shapes([w::Shape.points(points, :white)])
  build = -> { Array.new(64) { |i| canvas.x_bounds(i.to_f, i + 100.0) } }
else
  abort "usage: ruby -Ilib benchmark/chart.rb [chart|series|canvas]"
end
GC.start
start = Process.clock_gettime(Process::CLOCK_MONOTONIC)
views = build.call
elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - start
area = Ratatui::Rect.new(0, 0, 60, 12)
buffer = Ratatui::Buffer.empty(area)
snapshots = views.values_at(0, 31, 63).map do |view|
  buffer.reset
  view.render(area, buffer)
  buffer.lines.join("\n")
end
abort "missing chart data" unless snapshots.uniq.size == 3
puts format("64 views %.3f ms %s", elapsed * 1000, Digest::SHA256.hexdigest(snapshots.join))
