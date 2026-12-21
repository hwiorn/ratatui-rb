# frozen_string_literal: true

# Port of ratatui examples/apps/modifiers — a grid of fg/bg color combinations
# with every text modifier applied.

require_relative "../example_helper"

S = Ratatui::Style
W = Ratatui::Widgets

COLORS = %i[black dark_gray gray white red].freeze
MODIFIERS = [
  [], [:bold], [:dim], [:italic], [:underlined],
  [:slow_blink], [:rapid_blink], [:reversed], [:hidden], [:crossed_out]
].freeze

view = lambda do |frame|
  text_area, main = Ratatui::Layout.vertical(
    [Ratatui::Constraint.length(1), Ratatui::Constraint.min(0)]
  ).split(frame.area)

  frame.render_widget(
    W::Paragraph.new("Note: not all terminals support all modifiers")
                .style(S.new.fg(:red).add_modifier(:bold)),
    text_area
  )

  rows = Ratatui::Layout.vertical(Array.new(50) { Ratatui::Constraint.length(1) }).split(main)
  cells = rows.flat_map do |row|
    Ratatui::Layout.horizontal(Array.new(5) { Ratatui::Constraint.percentage(20) }).split(row)
  end

  index = 0
  COLORS.each do |bg|
    COLORS.each do |fg|
      MODIFIERS.each do |mods|
        name = (mods.first || "empty").to_s
        style = S.new.fg(fg).bg(bg).add_modifier(mods)
        frame.render_widget(W::Paragraph.new(Ratatui::Span.styled(name.ljust(12), style)), cells[index])
        index += 1
      end
    end
  end
end

ExampleHelper.run(view: view)
