# frozen_string_literal: true

# Resident memory that 3000 edits add to a 1000 line document (Linux only).
# Reading `lines` lets the caller change them and makes every later edit keep
# the whole document, so it is measured apart.
require "ratatui/textarea"

def resident_kilobytes = File.read("/proc/self/status")[/VmRSS:\s+(\d+)/, 1].to_i

[false, true].each do |exposed|
  text = Ratatui::TextArea.new(Array.new(1000) { |i| "row #{i} #{"abc " * 8}" })
  text.lines if exposed
  text.move_cursor(:doc_end)
  GC.start
  before = resident_kilobytes
  started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
  3000.times do |index|
    text.insert_str("x")
    text.insert_newline if (index % 40).zero?
  end
  elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
  GC.start
  puts format("lines read: %-5s %5.1f MB %7.1f us per edit", exposed,
              (resident_kilobytes - before) / 1024.0, elapsed * 1_000_000 / 3000)
end
