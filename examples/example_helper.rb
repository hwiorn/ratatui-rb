# frozen_string_literal: true

# Shared runner for the ported ratatui examples.
#
# Each example builds a `view` proc (and optionally an event `handle` proc) and
# calls `ExampleHelper.run`. Normally this opens a real terminal and loops until
# `q`/`Esc`. When `RATATUI_RB_SMOKE` is set it instead renders a single frame
# into a headless test backend and exits — used by the spec suite to verify
# every example loads and renders without a TTY.

$LOAD_PATH.unshift(File.expand_path("../lib", __dir__))
require "ratatui"

module ExampleHelper
  module_function

  # view:   ->(frame) { ... }            required — renders one frame
  # handle: ->(event) { ... }            optional — handles a crossterm event Hash
  # tick:   -> { ... }                   optional — called once per loop iteration
  # quit:   ->(event) { bool }           optional — overrides the default q/Esc quit
  def run(view:, handle: nil, tick: nil, setup: nil, teardown: nil, quit: method(:default_quit))
    # Scripted mode: feed a comma-separated list of synthetic keys (e.g.
    # "e,h,i" or "down,down,right") to the real handler, then dump the final
    # frame. Used by the spec suite to verify input -> state -> render.
    if ENV["RATATUI_RB_SCRIPT"]
      cols = Integer(ENV.fetch("RATATUI_RB_SMOKE_COLS", "80"))
      rows = Integer(ENV.fetch("RATATUI_RB_SMOKE_ROWS", "24"))
      terminal = Ratatui::Terminal.test(cols, rows)
      script_events(ENV["RATATUI_RB_SCRIPT"]).each do |event|
        break if quit.call(event)

        handle&.call(event)
      end
      terminal.draw { |frame| view.call(frame) }
      puts buffer_to_s(terminal.buffer, cols, rows)
      terminal.close
      return
    end

    if ENV["RATATUI_RB_SMOKE"]
      cols = Integer(ENV.fetch("RATATUI_RB_SMOKE_COLS", "80"))
      rows = Integer(ENV.fetch("RATATUI_RB_SMOKE_ROWS", "24"))
      frames = Integer(ENV.fetch("RATATUI_RB_SMOKE_FRAMES", "1"))
      terminal = Ratatui::Terminal.test(cols, rows)
      dumps = []
      frames.times do |i|
        terminal.draw { |frame| view.call(frame) }
        dumps << buffer_to_s(terminal.buffer, cols, rows) if ENV["RATATUI_RB_SMOKE_DUMP"]
        tick&.call if i < frames - 1
      end
      puts dumps.join("\n---FRAME---\n") if ENV["RATATUI_RB_SMOKE_DUMP"]
      terminal.close
      return
    end

    setup&.call
    setup_complete = true
    terminal = Ratatui::Terminal.new
    # Animated examples (those with a `tick`) need a steady frame rate, so the
    # loop redraws and ticks every interval regardless of input; non-animated
    # examples idle longer and just wait for the next key.
    interval = tick ? 33 : 200
    loop do
      terminal.draw { |frame| view.call(frame) }
      if Ratatui::Events.poll(interval)
        event = Ratatui::Events.read
        break if quit.call(event)

        handle&.call(event)
      end
      tick&.call
    end
  ensure
    terminal&.close
    teardown&.call if setup_complete
  end

  NAMED_KEYS = %w[
    down up left right tab back_tab enter esc backspace delete insert home end
    page_up page_down
  ].freeze

  # Turn a script token into a synthetic event Hash matching Events.read.
  # Key tokens: "j", "space", "down", ... Mouse tokens: "m:<action>:<col>:<row>"
  # e.g. "m:down:10:5", "m:drag:11:5".
  def script_events(script)
    script.split(",").map(&:strip).reject(&:empty?).map do |token|
      if token.start_with?("m:")
        _, action, col, row = token.split(":")
        { type: :mouse, action: action.to_sym, button: :left,
          column: col.to_i, row: row.to_i, modifiers: [] }
      else
        key =
          case token
          when "space" then " "
          when ->(t) { t.length == 1 } then token
          when ->(t) { NAMED_KEYS.include?(t) } then token.to_sym
          else token
          end
        { type: :key, key: key, modifiers: [], kind: :press }
      end
    end
  end

  # Render the buffer to a plain-text string (for verifying examples headlessly).
  def buffer_to_s(buffer, cols, rows)
    rows.times.map do |y|
      (0...cols).map { |x| buffer.cell(x, y)&.symbol || " " }.join.rstrip
    end.join("\n")
  end

  def default_quit(event)
    event[:type] == :key && (event[:key] == "q" || event[:key] == :esc)
  end

  # Split `area` into `count` equal vertical rows (a common example layout).
  def equal_rows(area, count)
    Ratatui::Layout.vertical(Array.new(count) { Ratatui::Constraint.ratio(1, count) }).split(area)
  end

  # A rect centered inside `area`, sized to the given width/height percentages
  # (ratatui's `Rect#centered`, which is not bound).
  def centered(area, pct_w, pct_h)
    middle = Ratatui::Layout.horizontal([
      Ratatui::Constraint.percentage((100 - pct_w) / 2),
      Ratatui::Constraint.percentage(pct_w),
      Ratatui::Constraint.percentage((100 - pct_w) / 2),
    ]).split(area)[1]
    Ratatui::Layout.vertical([
      Ratatui::Constraint.percentage((100 - pct_h) / 2),
      Ratatui::Constraint.percentage(pct_h),
      Ratatui::Constraint.percentage((100 - pct_h) / 2),
    ]).split(middle)[1]
  end
end
