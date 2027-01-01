# frozen_string_literal: true

require "ratatui"

module Ratatui
  module Widgets
    # Independent, mutable offsets measured in terminal cells.
    class ScrollViewState
      attr_reader :x, :y

      def initialize(x: 0, y: 0)
        self.x = x
        self.y = y
      end

      def x=(value)
        raise ArgumentError, "scroll offset must be an integer" unless value.is_a?(Integer)

        @x = value
      end

      def y=(value)
        raise ArgumentError, "scroll offset must be an integer" unless value.is_a?(Integer)

        @y = value
      end
    end

    # An off-screen buffer viewed through a bounded, scrollable rectangle.
    # Call render explicitly with a Frame or Buffer and optional state.
    class ScrollView
      attr_reader :buffer

      def initialize(width, height)
        unless width.is_a?(Integer) && height.is_a?(Integer) && width.positive? && height.positive?
          raise ArgumentError, "content dimensions must be positive integers"
        end

        @buffer = Ratatui::Buffer.empty(Ratatui::Rect.new(0, 0, width, height))
      end

      def render(target, area, state = ScrollViewState.new)
        return self if area.empty?

        bounds = target.area
        content = buffer.area
        state.x = state.x.clamp(0, [content.width - area.width, 0].max)
        state.y = state.y.clamp(0, [content.height - area.height, 0].max)
        height = [area.height, content.height - state.y].min
        width = [area.width, content.width - state.x].min
        height.times do |row|
          width.times do |column|
            target_x = area.x + column
            target_y = area.y + row
            next if target_x < bounds.x || target_y < bounds.y ||
                    target_x >= bounds.right || target_y >= bounds.bottom

            source_x = state.x + column
            source_y = state.y + row
            cell = buffer.cell(source_x, source_y)
            glyph_width = Ratatui::Span.raw(cell.symbol).width
            # Never emit a wide glyph whose continuation is outside the view.
            if column + glyph_width > width || target_x + glyph_width > bounds.right
              cell = Ratatui::Cell.new(" ").set_style(cell.style)
            end
            target.set_cell(target_x, target_y, cell)
          end
        end
        self
      end
    end
  end
end
