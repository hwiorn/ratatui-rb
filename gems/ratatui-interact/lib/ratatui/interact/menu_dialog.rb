# frozen_string_literal: true

require "ratatui/interact/selection_controls"

module Ratatui
  module Interact
    # A vertically selected list of actions.
    class Menu < ListPicker
    end

    # A message and choices with a terminal submit/cancel lifecycle.
    class Dialog
      attr_reader :status, :result

      def initialize(message, choices:)
        raise ArgumentError, "dialog needs at least one choice" if choices.empty?

        @message = message.to_s.dup.freeze
        @choices = choices.map { |choice| choice.to_s.dup.freeze }.freeze
        @selected = 0
        @status = :active
        @result = nil
      end

      def handle_key(event)
        return false unless @status == :active && event[:type] == :key && event[:kind] != :release
        return false unless Array(event[:modifiers]).empty?

        case event[:key]
        when :left then @selected = [@selected - 1, 0].max
        when :right then @selected = [@selected + 1, @choices.length - 1].min
        when :enter
          @result = @choices[@selected]
          @status = :submitted
        when :esc then @status = :cancelled
        else return false
        end
        true
      end

      def render(target, area)
        return self if area.empty?

        choices = @choices.each_with_index.map do |choice, index|
          index == @selected ? "[#{choice}]" : choice
        end
        paragraph = Ratatui::Widgets::Paragraph.new(@message + "\n" + choices.join(" "))
        if target.is_a?(Ratatui::Buffer)
          paragraph.render(area, target)
        else
          target.render_widget(paragraph, area)
        end
        self
      end
    end
  end
end
