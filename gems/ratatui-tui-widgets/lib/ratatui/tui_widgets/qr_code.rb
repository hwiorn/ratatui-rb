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
        drawing.copy_viewport_to(target, Ratatui::Rect.new(area.x, area.y, size, height), 0, 0)
        self
      end

      private

      # The drawn matrix. It never changes, so it is drawn once.
      def drawing
        @drawing ||= begin
          buffer = Ratatui::Buffer.empty(Ratatui::Rect.new(0, 0, size, height))
          height.times do |y|
            size.times { |x| buffer.set_cell(x, y, cell_at(x, y)) }
          end
          buffer
        end
      end

      def cell_at(x, y)
        if @mode == :cells
          return Ratatui::Cell.new(" ").set_bg(Ratatui::Color.named(dark?(x, y) ? :black : :white))
        end

        top = dark?(x, y * 2)
        bottom = dark?(x, y * 2 + 1)
        symbol = top ? (bottom ? "█" : "▀") : (bottom ? "▄" : " ")
        Ratatui::Cell.new(symbol).set_style(Ratatui::Style.new.fg(:black).bg(:white))
      end

      def dark?(x, y)
        row = y - QUIET_ZONE
        col = x - QUIET_ZONE
        row >= 0 && col >= 0 && row < @modules.length && col < @modules.length && @modules[row][col]
      end
    end
  end
end
