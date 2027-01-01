# frozen_string_literal: true

require "ratatui"

module Ratatui
  module Widgets
    # An encoded QR matrix with a four-module quiet zone.
    # Two module rows per cell by default; no image/PNG conversion.
    class QRCode
      QUIET_ZONE = 4

      def initialize(text, mode: :halfblocks)
        require "rqrcode"

        raise ArgumentError, "QR text must be a String" unless text.is_a?(String)
        raise ArgumentError, "QR text must have valid encoding" unless text.valid_encoding?
        raise ArgumentError, "unknown QR rendering mode" unless [:halfblocks, :cells].include?(mode)
        @mode = mode
        @modules = RQRCode::QRCode.new(text, level: :m).modules.map { |row| row.dup.freeze }.freeze
      rescue RQRCodeCore::QRCodeRunTimeError, RQRCodeCore::QRCodeArgumentError => error
        raise ArgumentError, error.message
      end

      def modules
        @modules.map(&:dup)
      end

      def size
        @modules.length + QUIET_ZONE * 2
      end

      def height
        @mode == :halfblocks ? (size + 1) / 2 : size
      end

      def render(target, area)
        bounds = target.area
        if area.width < size || area.height < height || area.x < bounds.x || area.y < bounds.y ||
           area.x + size > bounds.x + bounds.width || area.y + height > bounds.y + bounds.height
          raise ArgumentError, "QR footprint must fit inside the target"
        end
        style = Ratatui::Style.new.fg(:black).bg(:white)
        height.times do |y|
          size.times do |x|
            if @mode == :halfblocks
              top = dark?(x, y * 2)
              bottom = dark?(x, y * 2 + 1)
              symbol = top ? (bottom ? "█" : "▀") : (bottom ? "▄" : " ")
              cell = Ratatui::Cell.new(symbol).set_style(style)
            else
              cell = Ratatui::Cell.new(" ").set_bg(Ratatui::Color.named(dark?(x, y) ? :black : :white))
            end
            target.set_cell(area.x + x, area.y + y, cell)
          end
        end
        self
      end

      private

      def dark?(x, y)
        row = y - QUIET_ZONE
        col = x - QUIET_ZONE
        row >= 0 && col >= 0 && row < @modules.length && col < @modules.length && @modules[row][col]
      end
    end
  end
end
