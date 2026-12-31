# frozen_string_literal: true

require "ratatui"

module Ratatui
  module Interact
    # A label activated by keyboard or a routed left-button release.
    class Button
      attr_reader :label
      attr_accessor :disabled

      def initialize(label, disabled: false, &callback)
        @label = label.to_s
        @disabled = disabled
        @callback = callback
      end

      def handle_key(event)
        return false if disabled || event[:type] != :key || event[:kind] == :release
        return false unless Array(event[:modifiers]).empty?
        return false unless [:enter, " "].include?(event[:key])

        activate
        true
      end

      def handle_mouse(event)
        return false if disabled || event[:type] != :mouse
        return false unless event[:action] == :up && event[:button] == :left

        activate
        true
      end

      def render(target, area)
        return self if area.empty?

        viewport = Ratatui::Rect.new(area.x, area.y, area.width, 1)
        paragraph = Ratatui::Widgets::Paragraph.new(display_text)
        if target.is_a?(Ratatui::Buffer)
          paragraph.render(viewport, target)
        else
          target.render_widget(paragraph, viewport)
        end
        self
      end

      private

      def display_text
        label
      end

      def activate
        @callback.call if @callback
      end
    end

    # A boolean control; callbacks receive the new checked state.
    class Checkbox < Button
      def initialize(label, checked: false, disabled: false, &callback)
        super(label, disabled: disabled, &callback)
        @checked = checked
      end

      def checked?
        @checked
      end

      private

      def display_text
        "[#{checked? ? "x" : " "}] #{label}"
      end

      def activate
        @checked = !@checked
        @callback.call(@checked) if @callback
      end
    end
  end
end
