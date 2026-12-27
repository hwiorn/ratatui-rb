# frozen_string_literal: true

require "ratatui"
require "rspec/core"
require_relative "../spec/support/input_pty"

def median(label)
  samples = Array.new(7) do
    GC.start
    start = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    yield
    Process.clock_gettime(Process::CLOCK_MONOTONIC) - start
  end
  puts "#{label}: #{(samples.sort[3] * 1000).round(2)} ms"
end

parts = ["한글", "日本語", "é", "👩‍💻", "العربية"]
expected = Ratatui::Line.raw(parts.join).width
median("50k lines") do
  50_000.times { raise "width" unless Ratatui::Line.new(parts).width == expected }
end
# Model a retained label measured on successive redraws, not construction.
label = parts.join * 4096
line = Ratatui::Line.raw(label)
width = line.width
median("100 repeated widths (#{label.bytesize} bytes)") do
  100.times { raise "stale width" unless line.width == width }
end

body = (parts.join + "\x03") * 65_536
driver = InputPtyDriver.new
median("#{body.bytesize} bytes via PTY") do
  events = driver.run(["\e[200~#{body}\e[201~!"]).fetch(0)
  raise "paste" unless events.size == 2 && events.first == { type: :paste, text: body } && events.last[:key] == "!"
end
