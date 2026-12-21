# frozen_string_literal: true

require_relative "profile"

def measure(name, &work)
  100.times { work.call }
  times, objects = Array.new(11) do
    before = GC.stat(:total_allocated_objects)
    start = Process.clock_gettime(Process::CLOCK_MONOTONIC, :nanosecond)
    1000.times { work.call }
    elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC, :nanosecond) - start
    [elapsed.fdiv(1000), (GC.stat(:total_allocated_objects) - before).fdiv(1000)]
  end.transpose
  puts format("%-18s %9.1f ns/op %6.1f Ruby objects/op", name,
              Profile.percentile(times, 0.5), Profile.percentile(objects, 0.5))
end

terminal = Ratatui::Terminal.test(15, 2)
begin
  ["Hello", Ratatui::Span.raw("Hello"), Ratatui::Widgets::Paragraph.new("Hello")].each do |value|
    terminal.draw do |frame|
      area = frame.area
      measure(value.class.name) { frame.render_widget(value, area) }
    end
    abort "unexpected text: #{value.class}" unless terminal.lines.first.rstrip == "Hello"
  end
  measure("ListItem") { Ratatui::Widgets::ListItem.new("한글") }
  measure("Paragraph") { Ratatui::Widgets::Paragraph.new("Hello") }
ensure
  terminal.close
end
