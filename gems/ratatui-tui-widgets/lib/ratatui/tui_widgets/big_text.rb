# frozen_string_literal: true

require "ratatui"
require "ratatui/tui_widgets/version"
require "ratatui/tui_widgets/big_text_fonts"

module Ratatui
  module Widgets
    # Draws text in a big 8x8 pixel font.
    #
    # The glyphs and the pixel sizes follow the upstream tui-big-text widget.
    # Every character takes a block of cells: the width of the block is the
    # number of pixels of the pixel size and the height the number of rows of
    # the glyph.
    class BigText
      # How many pixels of the font one cell holds, for every pixel size.
      PIXELS_PER_CELL = {
        full: [1, 1],
        half_height: [1, 2],
        half_width: [2, 1],
        quadrant: [2, 2],
        third_height: [1, 3],
        sextant: [2, 3],
        quarter_height: [1, 4],
        octant: [2, 4]
      }.freeze

      # The symbols of the four quadrants of a cell.
      QUADRANT_SYMBOLS = [
        " ", "▘", "▝", "▀", "▖", "▌", "▞", "▛", "▗", "▚", "▐", "▜", "▄", "▙", "▟", "█",
      ].freeze

      # The symbols of the six sextants of a cell.
      SEXTANT_SYMBOLS = [
        " ", "🬀", "🬁", "🬂", "🬃", "🬄", "🬅", "🬆", "🬇", "🬈", "🬉", "🬊", "🬋", "🬌", "🬍", "🬎",
        "🬏", "🬐", "🬑", "🬒", "🬓", "▌", "🬔", "🬕", "🬖", "🬗", "🬘", "🬙", "🬚", "🬛", "🬜", "🬝",
        "🬞", "🬟", "🬠", "🬡", "🬢", "🬣", "🬤", "🬥", "🬦", "🬧", "▐", "🬨", "🬩", "🬪", "🬫", "🬬",
        "🬭", "🬮", "🬯", "🬰", "🬱", "🬲", "🬳", "🬴", "🬵", "🬶", "🬷", "🬸", "🬹", "🬺", "🬻", "█",
      ].freeze

      # The symbols of the eight octants of a cell.
      OCTANT_SYMBOLS = [
        " ", "𜺨", "𜺫", "🮂", "𜴀", "▘", "𜴁", "𜴂", "𜴃", "𜴄", "▝", "𜴅", "𜴆", "𜴇", "𜴈", "▀",
        "𜴉", "𜴊", "𜴋", "𜴌", "🯦", "𜴍", "𜴎", "𜴏", "𜴐", "𜴑", "𜴒", "𜴓", "𜴔", "𜴕", "𜴖", "𜴗",
        "𜴘", "𜴙", "𜴚", "𜴛", "𜴜", "𜴝", "𜴞", "𜴟", "🯧", "𜴠", "𜴡", "𜴢", "𜴣", "𜴤", "𜴥", "𜴦",
        "𜴧", "𜴨", "𜴩", "𜴪", "𜴫", "𜴬", "𜴭", "𜴮", "𜴯", "𜴰", "𜴱", "𜴲", "𜴳", "𜴴", "𜴵", "🮅",
        "𜺣", "𜴶", "𜴷", "𜴸", "𜴹", "𜴺", "𜴻", "𜴼", "𜴽", "𜴾", "𜴿", "𜵀", "𜵁", "𜵂", "𜵃", "𜵄",
        "▖", "𜵅", "𜵆", "𜵇", "𜵈", "▌", "𜵉", "𜵊", "𜵋", "𜵌", "▞", "𜵍", "𜵎", "𜵏", "𜵐", "▛",
        "𜵑", "𜵒", "𜵓", "𜵔", "𜵕", "𜵖", "𜵗", "𜵘", "𜵙", "𜵚", "𜵛", "𜵜", "𜵝", "𜵞", "𜵟", "𜵠",
        "𜵡", "𜵢", "𜵣", "𜵤", "𜵥", "𜵦", "𜵧", "𜵨", "𜵩", "𜵪", "𜵫", "𜵬", "𜵭", "𜵮", "𜵯", "𜵰",
        "𜺠", "𜵱", "𜵲", "𜵳", "𜵴", "𜵵", "𜵶", "𜵷", "𜵸", "𜵹", "𜵺", "𜵻", "𜵼", "𜵽", "𜵾", "𜵿",
        "𜶀", "𜶁", "𜶂", "𜶃", "𜶄", "𜶅", "𜶆", "𜶇", "𜶈", "𜶉", "𜶊", "𜶋", "𜶌", "𜶍", "𜶎", "𜶏",
        "▗", "𜶐", "𜶑", "𜶒", "𜶓", "▚", "𜶔", "𜶕", "𜶖", "𜶗", "▐", "𜶘", "𜶙", "𜶚", "𜶛", "▜",
        "𜶜", "𜶝", "𜶞", "𜶟", "𜶠", "𜶡", "𜶢", "𜶣", "𜶤", "𜶥", "𜶦", "𜶧", "𜶨", "𜶩", "𜶪", "𜶫",
        "▂", "𜶬", "𜶭", "𜶮", "𜶯", "𜶰", "𜶱", "𜶲", "𜶳", "𜶴", "𜶵", "𜶶", "𜶷", "𜶸", "𜶹", "𜶺",
        "𜶻", "𜶼", "𜶽", "𜶾", "𜶿", "𜷀", "𜷁", "𜷂", "𜷃", "𜷄", "𜷅", "𜷆", "𜷇", "𜷈", "𜷉", "𜷊",
        "𜷋", "𜷌", "𜷍", "𜷎", "𜷏", "𜷐", "𜷑", "𜷒", "𜷓", "𜷔", "𜷕", "𜷖", "𜷗", "𜷘", "𜷙", "𜷚",
        "▄", "𜷛", "𜷜", "𜷝", "𜷞", "▙", "𜷟", "𜷠", "𜷡", "𜷢", "▟", "𜷣", "▆", "𜷤", "𜷥", "█",
      ].freeze

      # The text of the widget.
      attr_reader :text

      # The style of the text.
      attr_accessor :style

      # The alignment of the text in the area.
      attr_accessor :alignment

      # The pixel size of the glyphs.
      attr_accessor :pixel_size

      def initialize(text, style: nil, alignment: :left, pixel_size: :full)
        @text = text.to_s
        @style = style
        @alignment = alignment
        @pixel_size = pixel_size
      end

      # The lines of the text.
      def lines
        @text.split("\n", -1)
      end

      # The pixels of the font that one cell holds.
      def pixels_per_cell
        PIXELS_PER_CELL.fetch(pixel_size) do
          raise ArgumentError, "unknown pixel size #{pixel_size.inspect}"
        end
      end

      # Draws the text into a target at an area.
      def render(target, area)
        step_x, step_y = pixels_per_cell
        width = (8 + step_x - 1) / step_x
        height = (8 + step_y - 1) / step_y

        lines.each_with_index do |line, row_index|
          y = area.y + row_index * height
          break if y >= area.y + area.height

          offset = alignment_offset(area.width, width, line.length)
          line.each_char.with_index do |char, column|
            x = area.x + offset + column * width
            next if x >= area.x + area.width
            # A letter that starts before the area is cut at its left side.
            next if x + width <= area.x

            render_char(target, char, x, y, width, height, step_x, step_y, area)
          end
        end
        self
      end

      private

      def alignment_offset(area_width, letter_width, letters)
        offset = case alignment
                 when :center then (area_width / 2) - (letters * letter_width) / 2
                 when :right then area_width - (letters * letter_width)
                 else 0
                 end
        # The text never starts before the area.
        [offset, 0].max
      end

      def render_char(target, char, x, y, width, height, step_x, step_y, area)
        glyph = BigTextFonts.glyph(char)
        return if glyph.nil?

        (0...glyph.length).step(step_y).each_with_index do |row, row_index|
          cell_y = y + row_index
          break if cell_y >= y + height
          next if cell_y < area.y || cell_y >= area.y + area.height

          (0...8).step(step_x).each_with_index do |col, column_index|
            cell_x = x + column_index
            next if cell_x >= x + width
            # The glyph is cut at the sides of the area.
            next if cell_x < area.x || cell_x >= area.x + area.width

            symbol = symbol_for_position(glyph, row, col)
            cell = Ratatui::Cell.new(symbol)
            cell = cell.set_style(style) if style
            target.set_cell(cell_x, cell_y, cell)
          end
        end
      end

      # The symbol of the cell that holds the pixel at the given row and column.
      def symbol_for_position(glyph, row, col)
        case pixel_size
        when :full
          row_bits(glyph, row) & (1 << col) != 0 ? "█" : " "
        when :half_height
          half_height_symbol(row_bits(glyph, row) & (1 << col), row_bits(glyph, row + 1) & (1 << col))
        when :half_width
          half_width_symbol(row_bits(glyph, row) & (1 << col), row_bits(glyph, row) & (1 << (col + 1)))
        when :quadrant
          quadrant_symbol(
            row_bits(glyph, row) & (1 << col),
            row_bits(glyph, row) & (1 << (col + 1)),
            row_bits(glyph, row + 1) & (1 << col),
            row_bits(glyph, row + 1) & (1 << (col + 1))
          )
        when :third_height
          sextant_symbol(
            row_bits(glyph, row) & (1 << col),
            row_bits(glyph, row) & (1 << (col + 1)),
            row_bits(glyph, row + 1) & (1 << col),
            row_bits(glyph, row + 1) & (1 << (col + 1)),
            row_bits(glyph, row + 2) & (1 << col),
            row_bits(glyph, row + 2) & (1 << (col + 1))
          )
        when :sextant
          sextant_symbol(
            row_bits(glyph, row) & (1 << col),
            row_bits(glyph, row) & (1 << (col + 1)),
            row_bits(glyph, row + 1) & (1 << col),
            row_bits(glyph, row + 1) & (1 << (col + 1)),
            row_bits(glyph, row + 2) & (1 << col),
            row_bits(glyph, row + 2) & (1 << (col + 1))
          )
        when :quarter_height
          octant_symbol(
            row_bits(glyph, row) & (1 << col),
            row_bits(glyph, row) & (1 << (col + 1)),
            row_bits(glyph, row + 1) & (1 << col),
            row_bits(glyph, row + 1) & (1 << (col + 1)),
            row_bits(glyph, row + 2) & (1 << col),
            row_bits(glyph, row + 2) & (1 << (col + 1)),
            row_bits(glyph, row + 3) & (1 << col),
            row_bits(glyph, row + 3) & (1 << (col + 1))
          )
        when :octant
          octant_symbol(
            row_bits(glyph, row) & (1 << col),
            row_bits(glyph, row) & (1 << (col + 1)),
            row_bits(glyph, row + 1) & (1 << col),
            row_bits(glyph, row + 1) & (1 << (col + 1)),
            row_bits(glyph, row + 2) & (1 << col),
            row_bits(glyph, row + 2) & (1 << (col + 1)),
            row_bits(glyph, row + 3) & (1 << col),
            row_bits(glyph, row + 3) & (1 << (col + 1))
          )
        end
      end

      def half_height_symbol(top, bottom)
        return " " if top.zero? && bottom.zero?
        return "▄" if top.zero?
        return "▀" if bottom.zero?

        "█"
      end

      def half_width_symbol(left, right)
        return " " if left.zero? && right.zero?
        return "▐" if left.zero?
        return "▌" if right.zero?

        "█"
      end

      def quadrant_symbol(top_left, top_right, bottom_left, bottom_right)
        index = bit(top_left) + (bit(top_right) << 1) + (bit(bottom_left) << 2) + (bit(bottom_right) << 3)
        QUADRANT_SYMBOLS[index]
      end

      def sextant_symbol(top_left, top_right, middle_left, middle_right, bottom_left, bottom_right)
        index = bit(top_left) + (bit(top_right) << 1) + (bit(middle_left) << 2) +
                (bit(middle_right) << 3) + (bit(bottom_left) << 4) + (bit(bottom_right) << 5)
        SEXTANT_SYMBOLS[index]
      end

      def octant_symbol(top_left, top_right, upper_middle_left, upper_middle_right,
                        lower_middle_left, lower_middle_right, bottom_left, bottom_right)
        index = bit(top_left) + (bit(top_right) << 1) + (bit(upper_middle_left) << 2) +
                (bit(upper_middle_right) << 3) + (bit(lower_middle_left) << 4) +
                (bit(lower_middle_right) << 5) + (bit(bottom_left) << 6) + (bit(bottom_right) << 7)
        OCTANT_SYMBOLS[index]
      end

      def bit(value)
        value.zero? ? 0 : 1
      end

      # The bits of a row of the glyph. A row that the glyph does not have is
      # empty.
      def row_bits(glyph, row)
        glyph[row] || 0
      end
    end
  end
end
