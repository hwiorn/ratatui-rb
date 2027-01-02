# frozen_string_literal: true

module Ratatui
  module Widgets
    # The width of a text in terminal cells.
    #
    # A character of the East Asian wide and fullwidth ranges takes two cells,
    # a combining mark takes none and every other character takes one.
    module DisplayWidth
      # The characters that take two cells.
      WIDE = /[\u{1100}-\u{115F}\u{2E80}-\u{A4CF}\u{AC00}-\u{D7A3}\u{F900}-\u{FAFF}\u{FE10}-\u{FE19}\u{FE30}-\u{FE6F}\u{FF00}-\u{FF60}\u{FFE0}-\u{FFE6}\u{1F300}-\u{1F64F}\u{1F900}-\u{1F9FF}\u{20000}-\u{3FFFD}]/

      # The marks that take no cell of their own.
      MARK = /\p{Mn}|\p{Me}|\p{Cf}/

      module_function

      # The width of a string in terminal cells.
      def width(string)
        return string.length if string.ascii_only?

        string.each_char.sum { |character| char_width(character) }
      end

      # The width of a character in terminal cells.
      def char_width(character)
        return 0 if character.match?(MARK)
        return 2 if character.match?(WIDE)

        1
      end

      # The text that fits in a number of cells.
      def fit(string, cells)
        return "" if cells <= 0
        return string[0, cells] if string.ascii_only?

        width = 0
        result = +""
        string.each_char do |character|
          size = char_width(character)
          break if width + size > cells

          result << character
          width += size
        end
        result
      end
    end
  end
end
