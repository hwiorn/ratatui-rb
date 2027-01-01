# frozen_string_literal: true
require "ratatui"
require "ratatui/ratatui_tachyonfx"

module Ratatui
  module Tachyonfx
    VERSION = "0.1.2"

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

        colors = target.foregrounds(area)
        target.set_foregrounds(area, Tachyonfx.fade_foregrounds(colors, @rgb, @duration_ms, elapsed_ms))
        self
      end
    end
  end
end
