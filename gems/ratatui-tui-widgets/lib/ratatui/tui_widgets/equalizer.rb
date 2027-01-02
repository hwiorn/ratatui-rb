# frozen_string_literal: true

require "ratatui"
require "ratatui/tui_widgets/version"

module Ratatui
  module Widgets
    # An equalizer: a vertical bar for every band.
    #
    # The bars are drawn from the bottom up and their colour runs from green
    # at the bottom to red at the top, the way the upstream tui-equalizer
    # widget does.
    class Equalizer
      # The width of a band on the screen.
      BAND_WIDTH = 2

      # The symbol of a bar.
      BAR = "▌"

      # The values of the bands, from 0.0 to 1.0.
      attr_reader :bands

      # How bright the bars are, from 0.0 to 1.0.
      attr_reader :brightness

      def initialize(bands: [], brightness: 1.0)
        @bands = bands
        @brightness = brightness
      end

      # Draws the equalizer into a target at an area.
      def render(target, area)
        # The bands share the colour of a row, so each row has one cell.
        cells = Array.new(area.height) { |index| bar_cell(index, area.height) }
        bands.each_with_index do |band, index|
          x = area.x + index * BAND_WIDTH
          # A band that starts past the area is not drawn.
          next if x >= area.x + area.width

          render_band(target, band, x, area, cells)
        end
        self
      end

      private

      def render_band(target, band, x, area, cells)
        value = band.to_f.clamp(0.0, 1.0)
        (value * area.height).to_i.times do |index|
          target.set_cell(x, area.y + area.height - index - 1, cells[index])
        end
      end

      # The cell of a row, counted from the bottom.
      def bar_cell(index, height)
        level = @brightness.clamp(0.0, 1.0) * 255.0
        position = index * (1.0 / height)
        rest = 1.0 - position
        red = (position < 0.5 ? position * 2.0 * level : level).to_i
        green = (position < 0.5 ? level : rest * 2.0 * level).to_i
        Ratatui::Cell.new(BAR).set_fg(Ratatui::Color.rgb(red, green, 0))
      end
    end
  end
end
