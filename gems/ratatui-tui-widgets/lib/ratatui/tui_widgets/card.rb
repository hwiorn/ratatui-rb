# frozen_string_literal: true

require "ratatui"
require "ratatui/tui_widgets/version"

module Ratatui
  module Widgets
    # A playing card.
    #
    # The card draws the rank art of the upstream tui-cards widget with the
    # four colour suit symbol in it.
    class Card
      RANKS = %i[ace two three four five six seven eight nine ten jack queen king].freeze
      SUITS = %i[spades hearts diamonds clubs].freeze

      # The symbol of a rank.
      RANK_SYMBOLS = {
        ace: "A", two: "2", three: "3", four: "4", five: "5", six: "6", seven: "7",
        eight: "8", nine: "9", ten: "T", jack: "J", queen: "Q", king: "K"
      }.freeze

      # The four colour symbol of a suit.
      SUIT_SYMBOLS = {
        spades: "♠\uFE0F", hearts: "♥\uFE0F", diamonds: "♦\uFE0F", clubs: "♣\uFE0F"
      }.freeze

      # The colour of a suit.
      SUIT_COLORS = {
        spades: :black, hearts: :red, diamonds: :blue, clubs: :green
      }.freeze

      TEMPLATES = {
        ace: <<~ART,
          ╭────────────╮
          │ A          │
          │            │
          │            │
          │     xx     │
          │            │
          │            │
          │          A │
          ╰────────────╯
        ART
        two: <<~ART,
          ╭────────────╮
          │ 2   xx     │
          │            │
          │            │
          │            │
          │            │
          │            │
          │     xx   2 │
          ╰────────────╯
        ART
        three: <<~ART,
          ╭────────────╮
          │ 3   xx     │
          │            │
          │            │
          │     xx     │
          │            │
          │            │
          │     xx   3 │
          ╰────────────╯
        ART
        four: <<~ART,
          ╭────────────╮
          │ 4xx    xx  │
          │            │
          │            │
          │            │
          │            │
          │            │
          │  xx    xx4 │
          ╰────────────╯
        ART
        five: <<~ART,
          ╭────────────╮
          │ 5xx    xx  │
          │            │
          │            │
          │     xx     │
          │            │
          │            │
          │  xx    xx5 │
          ╰────────────╯
        ART
        six: <<~ART,
          ╭────────────╮
          │ 6xx    xx  │
          │            │
          │            │
          │  xx    xx  │
          │            │
          │            │
          │  xx    xx6 │
          ╰────────────╯
        ART
        seven: <<~ART,
          ╭────────────╮
          │ 7xx    xx  │
          │            │
          │     xx     │
          │  xx    xx  │
          │            │
          │            │
          │  xx    xx7 │
          ╰────────────╯
        ART
        eight: <<~ART,
          ╭────────────╮
          │ 8xx    xx  │
          │            │
          │     xx     │
          │  xx    xx  │
          │     xx     │
          │            │
          │  xx    xx8 │
          ╰────────────╯
        ART
        nine: <<~ART,
          ╭────────────╮
          │ 9xx    xx  │
          │            │
          │  xx    xx  │
          │     xx     │
          │  xx    xx  │
          │            │
          │  xx    xx9 │
          ╰────────────╯

        ART
        ten: <<~ART,
          ╭────────────╮
          │10xx    xx  │
          │     xx     │
          │  xx    xx  │
          │            │
          │  xx    xx  │
          │     xx     │
          │  xx    xx10│
          ╰────────────╯
        ART
        jack: <<~ART,
          ╭────────────╮
          │ Jxx        │
          │       JJ   │
          │       JJ   │
          │       JJ   │
          │  JJ   JJ   │
          │   JJJJJ    │
          │        xxJ │
          ╰────────────╯
        ART
        queen: <<~ART,
          ╭────────────╮
          │ Qxx        │
          │   QQQQQ    │
          │  QQ   QQ   │
          │  QQ   QQ   │
          │  QQ   QQ   │
          │   QQQQ  Q  │
          │        xxQ │
          ╰────────────╯
                      
        ART
        king: <<~ART,
          ╭────────────╮
          │ Kxx        │
          │  KK    KK  │
          │  KK   KK   │
          │  KK KK     │
          │  KK   KK   │
          │  KK    KK  │
          │        xxK │
          ╰────────────╯
        ART
      }.freeze

      attr_reader :rank, :suit

      def initialize(rank: :ace, suit: :spades)
        @rank = rank
        @suit = suit
      end

      # The art of the rank.
      def template
        TEMPLATES.fetch(rank) do
          raise ArgumentError, "unknown rank #{rank.inspect}, known ranks: #{RANKS.join(", ")}"
        end
      end

      # Draws the card into a target at an area.
      def render(target, area)
        art = template.gsub("xx", suit_symbol)
        style = Ratatui::Style.new.fg(suit_color).bg(:white)
        art.split("\n", -1).each_with_index do |line, index|
          y = area.y + index
          break if y >= area.y + area.height

          # The card is cut at the width of the area.
          target.set_string(area.x, y, line.chars.first(area.width).join, style)
        end
        self
      end

      # The four colour symbol of the suit.
      def suit_symbol
        SUIT_SYMBOLS.fetch(suit) do
          raise ArgumentError, "unknown suit #{suit.inspect}, known suits: #{SUITS.join(", ")}"
        end
      end

      # The colour of the suit.
      def suit_color
        SUIT_COLORS.fetch(suit) do
          raise ArgumentError, "unknown suit #{suit.inspect}, known suits: #{SUITS.join(", ")}"
        end
      end
    end
  end
end
