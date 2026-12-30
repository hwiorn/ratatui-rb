# frozen_string_literal: true

require "ratatui"
require "ratatui/interact/version"

module Ratatui
  module Interact
    # Keeps the focusable components in order and knows which one has the
    # focus.
    #
    # The behaviour follows the focus manager of the upstream ratatui-interact
    # crate: the first registered component takes the focus, the focus moves in
    # a circle and removing the focused component keeps the focus on the same
    # index.
    class FocusManager
      def initialize
        @elements = []
        @current_index = nil
      end

      # Adds a component. A component that is already known is ignored.
      def register(element)
        return false if index_of(element)

        @elements << element
        @current_index = 0 if @current_index.nil?
        true
      end

      # Adds a list of components.
      def register_all(elements)
        elements.map { |element| register(element) }
      end

      # Forgets every component.
      def clear
        @elements.clear
        @current_index = nil
        self
      end

      # The component that has the focus.
      def current
        return nil if @current_index.nil?

        @elements[@current_index]
      end

      # The index of the component that has the focus.
      def current_index
        @current_index
      end

      # Whether the component has the focus.
      def focused?(element)
        !current.nil? && current.equal?(element)
      end

      # Moves the focus to the next component.
      def focus_next
        return self if @elements.empty?

        @current_index = @current_index.nil? ? 0 : (@current_index + 1) % @elements.length
        self
      end

      # Moves the focus to the previous component.
      def focus_previous
        return self if @elements.empty?

        @current_index = if @current_index.nil?
                           0
                         elsif @current_index.zero?
                           @elements.length - 1
                         else
                           @current_index - 1
                         end
        self
      end

      # Gives the focus to a component that is known.
      def focus(element)
        index = index_of(element)
        return false if index.nil?

        @current_index = index
        true
      end

      # Gives the focus to the component at an index.
      def focus_index(index)
        return false unless index.is_a?(Integer)
        return false if index.negative? || index >= @elements.length

        @current_index = index
        true
      end

      # Gives the focus to the first component.
      def focus_first
        @current_index = 0 unless @elements.empty?
        self
      end

      # Gives the focus to the last component.
      def focus_last
        @current_index = @elements.length - 1 unless @elements.empty?
        self
      end

      # Drops the focus.
      def unfocus
        @current_index = nil
        self
      end

      # Whether a component has the focus.
      def has_focus?
        !@current_index.nil?
      end

      # How many components are known.
      def length
        @elements.length
      end
      alias size length

      # Whether no component is known.
      def empty?
        @elements.empty?
      end

      # The components in order.
      def elements
        @elements.dup
      end

      # The index of a component. Two components with the same value are two
      # components, so they are told apart by their identity.
      def index_of(element)
        @elements.index { |known| known.equal?(element) }
      end

      # Forgets a component.
      def remove(element)
        index = index_of(element)
        return false if index.nil?

        @elements.delete_at(index)
        if @elements.empty?
          @current_index = nil
        elsif !@current_index.nil?
          if @current_index == index
            @current_index = @elements.length - 1 if @current_index >= @elements.length
          elsif @current_index > index
            @current_index -= 1
          end
        end
        true
      end
    end
  end
end
