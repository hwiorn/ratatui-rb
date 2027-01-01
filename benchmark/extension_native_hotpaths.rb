# frozen_string_literal: true

# Costs of the two native extension gems: a fade frame, an image frame and the
# longest pause an image encode causes in another Ruby thread.
require "json"
require "zlib"
require "ratatui"
require "ratatui/tachyonfx"
require "ratatui/image"

def clock = Process.clock_gettime(Process::CLOCK_MONOTONIC)

def measure(count)
  5.times { yield }
  samples = Array.new(5) do
    GC.start
    allocated = GC.stat(:total_allocated_objects)
    started = clock
    count.times { yield }
    [(clock - started) * 1_000_000 / count, (GC.stat(:total_allocated_objects) - allocated).fdiv(count)]
  end
  { median_us: samples.map(&:first).sort[2].round(2), median_alloc: samples.map(&:last).sort[2] }
end

def png(width, height)
  random = Random.new(1)
  rows = Array.new(height) { "\0".b + random.bytes(width * 3) }.join
  chunk = ->(type, data) { [data.bytesize].pack("N") + type + data + [Zlib.crc32(type + data)].pack("N") }
  "\x89PNG\r\n\x1a\n".b + chunk.("IHDR", [width, height, 8, 2, 0, 0, 0].pack("NNCCCCC")) +
    chunk.("IDAT", Zlib.deflate(rows, 1)) + chunk.("IEND", "")
end

# The longest time another thread went without running during the block.
def longest_pause
  running = true
  longest = 0.0
  thread = Thread.new do
    last = clock
    while running
      sleep 0.001
      now = clock
      longest = [longest, now - last].max
      last = now
    end
  end
  sleep 0.02
  longest = 0.0
  started = clock
  yield
  elapsed = clock - started
  running = false
  thread.join
  { encode_ms: (elapsed * 1000).round(1), longest_pause_ms: (longest * 1000).round(1) }
end

area = Ratatui::Rect.new(0, 0, 80, 24)
results = {}

buffer = Ratatui::Buffer.empty(area)
24.times { |y| buffer.set_string(0, y, "abcdefgh" * 10, Ratatui::Style.new.fg(Ratatui::Color.rgb(200, 100, y))) }
fade = Ratatui::Tachyonfx::FadeTo.new([0, 0, 0], duration_ms: 1000)
results[:fade_80x24] = measure(30) { fade.render(buffer, area, elapsed_ms: 1) }

small = png(160, 120)
%w[kitty sixel].each do |protocol|
  image = Ratatui::Image::ProtocolImage.new(small, protocol: protocol, width: 40, height: 20)
  results[:"#{protocol}_render_40x20"] = measure(50) { image.render(buffer, area) }
end

large = png(1000, 1000)
%w[kitty sixel].each do |protocol|
  results[:"#{protocol}_encode_1000x1000"] =
    longest_pause { Ratatui::Image::ProtocolImage.new(large, protocol: protocol, width: 40, height: 20) }
end

puts JSON.pretty_generate(ruby: RUBY_DESCRIPTION, results: results)
