# frozen_string_literal: true

require "benchmark"
require "ratatui"

widgets = Ratatui::Widgets
list = widgets::List.new(1_000.times.map { |i| widgets::ListItem.new("item #{i}") })
state = widgets::ListState.new
terminal = Ratatui::Terminal.test(80, 24)
begin
  draw = -> { terminal.draw { |frame| frame.render_stateful_widget(list, frame.area, state) } }
  draw.call
  samples = 5.times.map { Benchmark.realtime { 100.times { draw.call } } }
  abort "unexpected output" unless terminal.buffer.cell(0, 0).symbol == "i"
  puts format("100 list frames, median of 5: %.2f ms", samples.sort[2] * 1_000)
ensure
  terminal.close
end
