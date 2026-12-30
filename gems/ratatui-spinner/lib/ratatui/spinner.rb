# frozen_string_literal: true

require "ratatui"
require "ratatui/spinner/version"

module Ratatui
  # A spinner is an animation frame drawn into one cell.
  #
  # The spinner owns the tick, so the application decides when the animation
  # advances. It draws into anything that takes a cell: a frame during a draw
  # block, or a buffer built for a test.
  #
  #   spinner = Ratatui::Spinner.new
  #   terminal.draw do |frame|
  #     spinner.tick!
  #     spinner.render(frame, frame.area)
  #   end
  class Spinner
    # The frame sequences a spinner style can show.
    FRAMES = {
      dots: %w[⠋ ⠙ ⠹ ⠸ ⠼ ⠴ ⠦ ⠧ ⠇ ⠏],
      line: %w[| / - \\],
      bounce: %w[⠁ ⠂ ⠄ ⠂]
    }.transform_values(&:freeze).freeze

    # The style of the drawn cell, or nil for the terminal default.
    attr_reader :style

    # The style name of the frame sequence.
    attr_reader :name

    # The current tick, counted from the first frame.
    attr_reader :tick

    def initialize(name: :dots, style: nil, tick: 0)
      @name = name
      @style = style
      @tick = tick
      # An unknown style fails here, not on the first draw.
      self.class.frames(name)
    end

    # The frame sequence of a style name.
    def self.frames(name)
      FRAMES.fetch(name) do
        raise ArgumentError, "unknown spinner style #{name.inspect}, known styles: #{FRAMES.keys.join(", ")}"
      end
    end

    # The frame sequence of this spinner. The array is a copy, so the caller
    # cannot change the frames of every spinner.
    def frames
      self.class.frames(name).dup
    end

    # The symbol of the current frame.
    def symbol
      sequence = self.class.frames(name)
      sequence[tick % sequence.length]
    end

    # Advances the animation by one frame and returns the spinner.
    def tick!
      @tick += 1
      self
    end

    # Draws the current frame into the first cell of the area.
    #
    # The target takes a cell at an absolute position, so both a frame and a
    # buffer work.
    def render(target, area)
      # An area without a cell has nothing to draw in.
      return self if area.width <= 0 || area.height <= 0

      cell = Ratatui::Cell.new(symbol)
      cell = cell.set_style(style) if style
      target.set_cell(area.x, area.y, cell)
      self
    end
  end
end
