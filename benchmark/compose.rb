# frozen_string_literal: true

require "ratatui"
require "digest"

kind, mode = ARGV
abort "usage: compose.rb line|text wrapped|direct" unless %w[line text].include?(kind) && %w[wrapped direct].include?(mode)
target, part = kind == "line" ? [Ratatui::Line, Ratatui::Span] : [Ratatui::Text, Ratatui::Line]
values = Array.new(10_000) { |i| "한글#{i}" }
GC.start
before = GC.stat(:total_allocated_objects)
start = Process.clock_gettime(Process::CLOCK_MONOTONIC)
result = target.new(mode == "direct" ? values : values.map { |s| part.raw(s) })
elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - start
objects = GC.stat(:total_allocated_objects) - before
puts format("%s %s %.3f %d %s", kind, mode, elapsed * 1000, objects, Digest::SHA256.hexdigest(result.to_s))
