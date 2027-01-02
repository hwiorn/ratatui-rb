# frozen_string_literal: true

require "ratatui"
require "ratatui/tui_widgets/version"
require "ratatui/tui_widgets/display_width"

module Ratatui
  module Widgets
    # A popup that sits in the middle of the area.
    #
    # The popup sizes itself to its body and centers itself in the area, the
    # way the upstream tui-popup widget does.
    class Popup
      TOP_LEFT = "╭"
      TOP_RIGHT = "╮"
      BOTTOM_LEFT = "╰"
      BOTTOM_RIGHT = "╯"
      HORIZONTAL = "─"
      VERTICAL = "│"

      # The body of the popup.
      attr_reader :body

      # The title drawn on the top border.
      attr_accessor :title

      # The style of the popup.
      attr_accessor :style

      # The style of the border.
      attr_accessor :border_style

      def initialize(body)
        @body = body.to_s
        @title = nil
        @style = nil
        @border_style = nil
      end

      # The lines of the body.
      def lines
        @body.split("\n", -1)
      end

      # Draws the popup into a target at an area.
      def render(target, area)
        rect = popup_area(area)
        clear(target, rect)
        draw_border(target, rect)
        draw_body(target, rect)
        self
      end

      # Where the popup sits in the area.
      def popup_area(area)
        measure
        width = [@body_width + 2, area.width].min
        height = [@body_lines.length + 2, area.height].min
        x = area.x + (area.width - width) / 2
        y = area.y + (area.height - height) / 2
        Ratatui::Rect.new(x, y, width, height)
      end

      private

      # Measures the body again only when its text changed.
      def measure
        return if @measured_body == @body

        @measured_body = @body.dup.freeze
        @body_lines = lines
        @body_width = @body_lines.map { |line| DisplayWidth.width(line) }.max.to_i
        @fitted_width = nil
      end

      # The body lines cut to a number of cells.
      def fitted_lines(cells)
        return @fitted_lines if @fitted_width == cells

        @fitted_width = cells
        @fitted_lines = @body_lines.map { |line| DisplayWidth.fit(line, cells) }
      end

      def clear(target, rect)
        style = @style || Ratatui::Style.new
        rect.height.times do |index|
          target.set_string(rect.x, rect.y + index, " " * rect.width, style)
        end
      end

      def draw_border(target, rect)
        style = @border_style || @style || Ratatui::Style.new
        # An area that is too small for a border has no border.
        return if rect.width < 2 || rect.height < 2

        top = TOP_LEFT + HORIZONTAL * (rect.width - 2) + TOP_RIGHT
        bottom = BOTTOM_LEFT + HORIZONTAL * (rect.width - 2) + BOTTOM_RIGHT
        target.set_string(rect.x, rect.y, top, style)
        target.set_string(rect.x, rect.y + rect.height - 1, bottom, style)
        side = Ratatui::Cell.new(VERTICAL).set_style(style)
        rect.height.times do |index|
          next if index.zero? || index == rect.height - 1

          target.set_cell(rect.x, rect.y + index, side)
          target.set_cell(rect.x + rect.width - 1, rect.y + index, side)
        end
        return if @title.nil? || @title.empty?

        title = DisplayWidth.fit(@title.to_s, rect.width - 2)
        target.set_string(rect.x + 1, rect.y, title, style)
      end

      def draw_body(target, rect)
        style = @style || Ratatui::Style.new
        inner_width = rect.width - 2
        inner_height = rect.height - 2
        return if inner_width <= 0 || inner_height <= 0

        fitted_lines(inner_width).each_with_index do |line, index|
          y = rect.y + 1 + index
          break if y >= rect.y + rect.height - 1

          # The text is cut at the border of the popup.
          target.set_string(rect.x + 1, y, line, style)
        end
      end
    end
  end
end
