# frozen_string_literal: true

require "ratatui"

module Ratatui
  module Widgets
    # A single-line prompt with explicit submission and cancellation.
    # Cursor positions count grapheme clusters, not bytes or terminal cells.
    class TextPrompt
      attr_reader :label, :cursor, :status

      def initialize(label, value: "")
        @label = label.to_s
        @initial = value.to_s.dup.freeze
        reset
      end

      def value
        @characters.join
      end

      def reset
        @characters = @initial.scan(/\X/)
        @cursor = @characters.length
        @status = :active
        self
      end

      def handle(event)
        return false unless @status == :active && event.is_a?(Hash)
        if event[:type] == :paste
          insert(event[:text].to_s)
          return true
        end
        return false unless event[:type] == :key
        return false if event[:kind] == :release
        return false unless (Array(event[:modifiers]) & [:control, :alt, :super]).empty?

        case event[:key]
        when :enter then @status = :submitted
        when :esc then @status = :cancelled
        when :home then @cursor = 0
        when :end then @cursor = @characters.length
        when :left then @cursor = [@cursor - 1, 0].max
        when :right then @cursor = [@cursor + 1, @characters.length].min
        when :backspace
          if @cursor.positive?
            @cursor -= 1
            @characters.delete_at(@cursor)
          end
        when :delete then @characters.delete_at(@cursor)
        else
          character = event[:key]
          return false unless character.is_a?(String) && character.scan(/\X/).length == 1

          insert(character)
        end
        true
      end

      def render(target, area)
        return self if area.empty?

        # The native Paragraph clips display cells, including wide glyphs.
        viewport = Ratatui::Rect.new(area.x, area.y, area.width, 1)
        paragraph = Ratatui::Widgets::Paragraph.new(label + value)
        if target.is_a?(Ratatui::Buffer)
          paragraph.render(viewport, target)
        else
          target.render_widget(paragraph, viewport)
        end
        self
      end

      private

      def insert(text)
        # This prompt is single-line; pasted line boundaries become spaces.
        characters = text.gsub(/\r\n|[\r\n]/, " ").scan(/\X/)
        @characters.insert(@cursor, *characters)
        @cursor += characters.length
      end
    end
  end
end
