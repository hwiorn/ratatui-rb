# frozen_string_literal: true

require "ratatui"
require "ratatui/interact/version"

module Ratatui
  module Interact
    # Sends the mouse events of the terminal to the components.
    #
    # The component that is under the cursor takes the event. A press also
    # captures the mouse, so the drag and the release of the press reach the
    # same component even when the cursor moves away.
    class MouseRouter
      # A component and the area it draws in.
      Entry = Struct.new(:component, :area)

      def initialize
        @entries = []
        @captured = nil
      end

      # Adds a component with the area it draws in.
      def add(component, area)
        @entries.reject! { |entry| entry.component.equal?(component) }
        @entries << Entry.new(component, area)
        self
      end

      # Forgets every component.
      def clear
        @entries.clear
        @captured = nil
        self
      end

      # The components with their areas.
      def entries
        @entries.dup
      end

      # Sends a mouse event to a component.
      def handle(event)
        return false unless event.is_a?(Hash)

        component = @captured || component_at(event[:column], event[:row])
        return false if component.nil?
        return false unless component.respond_to?(:handle_mouse)

        case event[:action]
        when :down
          @captured = component
        when :up
          @captured = nil
        end

        component.handle_mouse(event)
      end

      private

      def component_at(column, row)
        return nil if column.nil? || row.nil?

        position = Ratatui::Position.new(column, row)
        @entries.reverse_each do |entry|
          return entry.component if entry.area.contains?(position)
        end
        nil
      end
    end
  end
end
