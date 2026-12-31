# frozen_string_literal: true

require "ratatui"

module Ratatui
  module Widgets
    # An encoded QR matrix with a four-module quiet zone.
    # Each module occupies one terminal cell, without image/PNG conversion.
    class QRCode
      QUIET_ZONE = 4

      def initialize(text)
        require "rqrcode"

        @modules = RQRCode::QRCode.new(text, level: :m).modules.map { |row| row.dup.freeze }.freeze
      end

      def modules
        @modules.map(&:dup)
      end

      def size
        @modules.length + QUIET_ZONE * 2
      end

      def render(target, area)
        if area.width < size || area.height < size
          raise ArgumentError, "QR code requires an area of at least #{size} by #{size} cells"
        end

        dark = Ratatui::Cell.new(" ").set_bg(Ratatui::Color.named(:black))
        light = Ratatui::Cell.new(" ").set_bg(Ratatui::Color.named(:white))
        size.times do |y|
          size.times do |x|
            row = y - QUIET_ZONE
            col = x - QUIET_ZONE
            black = row >= 0 && col >= 0 && row < @modules.length && col < @modules.length && @modules[row][col]
            target.set_cell(area.x + x, area.y + y, black ? dark : light)
          end
        end
        self
      end
    end
  end
end
