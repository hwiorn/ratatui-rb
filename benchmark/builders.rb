# frozen_string_literal: true

require "ratatui"

w = Ratatui::Widgets
kind = ARGV.fetch(0)
values = Array.new(10_000) { |i| i % 100 }
case kind
when "chart", "group"
  klass = kind == "chart" ? w::BarChart : w::BarGroup
  mode = ARGV.fetch(1)
  abort "expected direct or wrapped" unless %w[direct wrapped].include?(mode)
  build = -> { klass.new(mode == "direct" ? values : values.map { |v| w::Bar.new(v) }) }
when "tabs", "gauge", "line"
  widget = case kind
           when "tabs" then w::Tabs.new(values.map(&:to_s))
           when "gauge" then w::Gauge.new
           when "line" then w::LineGauge.new
           end
  build = -> { Array.new(64) { |i| kind == "tabs" ? widget.select(i) : widget.ratio(i / 64.0) } }
else
  abort "expected chart, group, tabs, gauge or line"
end
GC.start
before = GC.stat(:total_allocated_objects)
start = Process.clock_gettime(Process::CLOCK_MONOTONIC)
result = build.call
elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - start
objects = GC.stat(:total_allocated_objects) - before
abort "missing result" unless result
puts format("%s %.4f ms %d objects", kind, elapsed * 1000, objects)
