# frozen_string_literal: true

require "ratatui"

terminal = Ratatui::Terminal.test(200, 60)
begin
  terminal.draw { |frame| frame.render_full(Ratatui::Widgets::Fill.new("#")) }
  {
    buffer_cell: -> { terminal.buffer.cell(100, 30) },
    cell: -> { terminal.cell(100, 30) },
    lines_row: -> { terminal.lines.fetch(30) },
    line: -> { terminal.line(30) }
  }.each do |name, read|
    value = read.call
    valid = value.is_a?(String) ? value == "#" * 200 : value.symbol == "#"
    abort "incorrect snapshot" unless valid
    times, counts = Array.new(11) do
      before = GC.stat(:total_allocated_objects)
      start = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      100.times { read.call }
      elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - start
      [elapsed * 10_000, (GC.stat(:total_allocated_objects) - before).fdiv(100)]
    end.transpose
    puts format("%s %.3f %.2f", name, times.sort[5], counts.sort[5])
  end
ensure
  terminal.close
end
