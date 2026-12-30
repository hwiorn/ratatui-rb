# frozen_string_literal: true

require "ratatui"
require "ratatui/tui_widgets/version"

module Ratatui
  module Widgets
    # Draws one character with line drawing characters.
    #
    # The art follows the upstream tui-box-text widget: every character has
    # an art of up to three lines.
    class BoxChar
      # The art of every character the widget knows.
      CHARS = {
        " " => " ",
        "!" => "│\n╵\n╵",
        "\"" => "╭╭",
        "#" => "┼─┼\n┼─┼",
        "$" => "╭┼╴\n└┼┐\n╶┼╯",
        "%" => "o╱\n╱o",
        "&" => "╭─╮\n╭╲╯\n╰─╲",
        "\\'" => "╭",
        "(" => "╭\n│\n╰",
        ")" => "╮\n│\n╯",
        "*" => "\n\n*\n",
        "+" => "\n ╷\n╶┼╴\n ╵",
        "," => "\n\n\n╯",
        "-" => "\n\n──\n",
        "." => "\n\n.\n",
        "/" => "\n ╱\n╱\n",
        "0" => "╭─╮\n│╱│\n╰─╯",
        "1" => "\n╶┐\n │\n─┴─",
        "2" => "╶─╮\n┌─┘\n└─╴",
        "3" => "╶─╮\n╶─┤\n╶─╯",
        "4" => "╷ ╷\n╰─┤\n  ╵",
        "5" => "┌─╴\n└─╮\n╰─╯",
        "6" => "╭─╴\n├─╮\n╰─╯",
        "7" => "╶─┐\n ╱\n╵  ",
        "8" => "╭─╮\n├─┤\n╰─╯",
        "9" => "╭─╮\n╰─┤\n╶─╯",
        ":" => "╷\n╵\n│\n",
        ";" => "╷\n╵\n╯",
        "<" => "\n╱\n╲\n",
        "=" => "\n──\n──",
        ">" => "\n╲\n╱\n",
        "?" => "\n╶─╮\n ╭╯\n ╷",
        "@" => "╭─╮\n╭╮│\n╰┴╯",
        "A" => "╭─╮\n├─┤\n╵ ╵",
        "B" => "┌╮\n├┴╮\n╰─╯",
        "C" => "╭─╮\n│\n╰─╯",
        "D" => "┌─╮\n│ │\n└─╯",
        "E" => "┌─╴\n├─\n└─╴",
        "F" => "┌─╴\n├─\n╵  ",
        "G" => "╭─╮\n│─╮\n╰─╯",
        "H" => "╷ ╷\n├─┤\n╵ ╵",
        "I" => "╶┬╴\n │\n╶┴╴",
        "J" => " ╶┐\n  │\n╰─╯",
        "K" => "╷╭\n├┴╮\n╵ ╵",
        "L" => "╷\n│\n└──",
        "M" => "╭┬╮\n│││\n╵╵╵",
        "N" => "╭─╮\n│ │\n╵ ╵",
        "O" => "╭─╮\n│ │\n╰─╯",
        "P" => "┌─╮\n├─╯\n╵  ",
        "Q" => "╭─╮\n│ │\n╰─╳",
        "R" => "┌─╮\n├┬╯\n╵╰ ",
        "S" => "╭─╮\n╰─╮ \n╰─╯",
        "T" => "\n╶┬╴\n │\n ╵",
        "U" => "╷ ╷\n│ │\n╰─╯",
        "V" => "╷ ╷\n│ │\n└─╯",
        "W" => "╷╷╷\n│││\n╰┴╯",
        "X" => "╮ ╭\n╰─╮ \n╯ ╰",
        "Y" => "╮ ╭\n╰┬╯ \n ╵",
        "Z" => "╶─╮\n ╱\n╰─╴",
        "[" => "┌─\n│\n└─",
        "\\\\" => "\n╲\n ╲\n",
        "]" => "─┐\n │\n─┘",
        "^" => "╱╲",
        "_" => "\n\n──",
        "`" => "╮",
        "{" => "\n╭\n┤\n╰",
        "|" => "│\n│\n│",
        "}" => "╮\n├\n╯",
        "~" => "\n╭╮\n ╰╯",
      }.freeze

      # The character the widget draws.
      attr_reader :char

      def initialize(char)
        @char = char.to_s
      end

      # The art of the character.
      def art
        CHARS.fetch(key, " ")
      end

      # The key of the character in the table.
      def key
        letter = char.upcase
        letter.empty? ? " " : letter[0]
      end

      # Draws the character into a target at an area.
      def render(target, area)
        art.split("\n", -1).each_with_index do |line, index|
          y = area.y + index
          break if y >= area.y + area.height

          line.chars.each_with_index do |symbol, column|
            x = area.x + column
            break if x >= area.x + area.width

            target.set_cell(x, y, Ratatui::Cell.new(symbol))
          end
        end
        self
      end
    end
  end
end
