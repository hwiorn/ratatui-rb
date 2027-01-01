# frozen_string_literal: true
require "json"
require "ratatui/ratatui_image_rb"

module Ratatui
  module Image
    VERSION = "0.1.2"

    # Static image geometry. Explicitly obtain and emit delete_sequence when
    # discarding a Kitty image; no finalizer or constructor writes to a terminal.
    class ProtocolImage
      attr_reader :width, :height

      def initialize(bytes, protocol:, width:, height:, image_id: 1)
        require "ratatui"

        @width = width
        @height = height
        packet = JSON.parse(Image.encode_packet(bytes, protocol, width, height, image_id))
        @delete = packet.fetch("delete")&.freeze
        @cells = packet.fetch("cells").map do |entry|
          cell = Ratatui::Cell.new(entry.fetch("symbol"))
          cell = cell.set_fg(Ratatui::Color.rgb(*entry["fg"])) if entry["fg"]
          cell = cell.set_bg(Ratatui::Color.rgb(*entry["bg"])) if entry["bg"]
          cell.with_diff_option(entry.fetch("diff"), entry.fetch("width"))
        end.freeze
      end

      def delete_sequence
        @delete&.dup
      end

      def render(target, area)
        if area.width < width || area.height < height
          raise ArgumentError, "image requires at least #{width} by #{height} cells"
        end
        bounds = target.area
        if area.x < bounds.x || area.y < bounds.y ||
           area.x + width > bounds.x + bounds.width ||
           area.y + height > bounds.y + bounds.height
          raise ArgumentError, "image destination is outside the target area"
        end
        @cells.each_with_index do |cell, index|
          target.set_cell(area.x + index % width, area.y + index / width, cell)
        end
        self
      end
    end
  end
end
