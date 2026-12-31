# frozen_string_literal: true
require "ratatui"
require "ratatui/ratatui_tachyonfx"

module Ratatui
  module Tachyonfx
    VERSION = "0.1.0"

    # A stateless foreground fade evaluated at an absolute elapsed time.
    class FadeTo
      def initialize(rgb, duration_ms:)
        @rgb = rgb.dup.freeze
        @duration_ms = duration_ms
      end

      def render(target, area, elapsed_ms:)
        return self if area.empty?

        if area.width * area.height > 1_000_000
          raise ArgumentError, "grid exceeds one million cells"
        end

        cells = area.height.times.flat_map do |row|
          area.width.times.map { |col| target.cell(area.x + col, area.y + row) }
        end
        # Color conversion stays in Ruby; only RGB byte triples cross the ABI.
        colors = cells.map { |cell| rgb(cell.style.fg) }
        rows = Array.new(area.height) { " " * area.width }
        result = Tachyonfx.fade_rgb(rows, colors, @rgb, @duration_ms, elapsed_ms)
        cells.each_with_index do |cell, index|
          cell = cell.set_fg(Ratatui::Color.rgb(*result[index]))
          target.set_cell(area.x + index % area.width, area.y + index / area.width, cell)
        end
        self
      end

      private

      def rgb(color)
        string = color.to_s
        if string.match?(/\A#[0-9a-f]{6}\z/i)
          return string.delete_prefix("#").scan(/../).map { |byte| byte.to_i(16) }
        end
        named = { "Black" => [0, 0, 0], "Red" => [255, 0, 0], "Green" => [0, 128, 0],
                  "Blue" => [0, 0, 255], "White" => [255, 255, 255] }
        named.fetch(string) { raise ArgumentError, "fade input needs RGB or supported named colors" }
      end
    end
  end
end
