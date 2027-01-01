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

        content = buffer.area
        state.x = state.x.clamp(0, [content.width - area.width, 0].max)
        state.y = state.y.clamp(0, [content.height - area.height, 0].max)
        buffer.copy_viewport_to(target, area, state.x, state.y)
        self
      end
    end
  end
end
