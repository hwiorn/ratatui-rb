# frozen_string_literal: true

require "ratatui"
require "ratatui/interact/version"
require "ratatui/interact/focus_manager"
require "ratatui/interact/mouse_router"

module Ratatui
  module Interact
    # Routes the events of the terminal to the components.
    #
    # A key event goes to the component that has the focus, a mouse event goes
    # to the component under the cursor.
    class Router
      # The focus of the components.
      attr_reader :focus

      # The mouse of the components.
      attr_reader :mouse

      def initialize(focus: FocusManager.new, mouse: MouseRouter.new)
        @focus = focus
        @mouse = mouse
      end

      # Handles an event of the terminal.
      def handle(event)
        return false unless event.is_a?(Hash)

        case event[:type]
        when :key then handle_key(event)
        when :mouse then @mouse.handle(event)
        else false
        end
      end

      # Sends a key event to the component that has the focus.
      def handle_key(event)
        component = @focus.current
        return false if component.nil?
        return false unless component.respond_to?(:handle_key)

        component.handle_key(event)
      end
    end
  end
end
