# frozen_string_literal: true

# Port of ratatui examples/apps/constraints — a tabbed demo of how each
# Constraint type lays widgets out. h/l (or arrows) switch tabs, q quits.

require_relative "../example_helper"

C = Ratatui::Constraint
S = Ratatui::Style
W = Ratatui::Widgets

TABS = %i[Length Percentage Ratio Fill Min Max].freeze
COLORS = { Length: :blue, Percentage: :green, Ratio: :red, Fill: :cyan, Min: :magenta, Max: :yellow }.freeze

# Each example is a list of [constraint, label] pairs laid out horizontally.
EXAMPLES = {
  Length: [
    [[C.length(20), "Len(20)"], [C.min(0), "Min(0)"]],
    [[C.length(40), "Len(40)"], [C.min(0), "Min(0)"]],
    [[C.length(20), "Len(20)"], [C.length(20), "Len(20)"], [C.min(0), "Min(0)"]],
  ],
  Percentage: [
    [[C.percentage(75), "75%"], [C.min(0), "Min(0)"]],
    [[C.percentage(50), "50%"], [C.percentage(50), "50%"]],
    [[C.percentage(25), "25%"], [C.percentage(25), "25%"], [C.percentage(50), "50%"]],
  ],
  Ratio: [
    [[C.ratio(1, 2), "1/2"], [C.ratio(1, 2), "1/2"]],
    [[C.ratio(1, 4), "1/4"], [C.ratio(3, 4), "3/4"]],
  ],
  Fill: [
    [[C.fill(1), "Fill(1)"], [C.fill(1), "Fill(1)"]],
    [[C.fill(1), "Fill(1)"], [C.fill(2), "Fill(2)"]],
    [[C.fill(1), "Fill(1)"], [C.fill(2), "Fill(2)"], [C.fill(3), "Fill(3)"]],
  ],
  Min: [
    [[C.min(20), "Min(20)"], [C.min(20), "Min(20)"], [C.min(20), "Min(20)"]],
    [[C.min(20), "Min(20)"], [C.percentage(20), "20%"]],
  ],
  Max: [
    [[C.max(20), "Max(20)"], [C.min(0), "Min(0)"]],
    [[C.max(40), "Max(40)"], [C.min(0), "Min(0)"]],
  ],
}.freeze

selected = 0

view = lambda do |frame|
  tab = TABS[selected]
  color = COLORS[tab]
  tabs_area, demo = Ratatui::Layout.vertical(
    [C.length(1), C.fill(1)]
  ).split(frame.area)

  frame.render_widget(
    W::Tabs.new(TABS.map(&:to_s)).select(selected)
           .highlight_style(S.new.fg(color).add_modifier(:bold))
           .divider("|"),
    tabs_area
  )

  examples = EXAMPLES[tab]
  rows = Ratatui::Layout.vertical(Array.new(examples.length) { C.length(3) }).split(demo)
  examples.each_with_index do |pairs, i|
    cells = Ratatui::Layout.horizontal(pairs.map(&:first)).split(rows[i])
    pairs.each_with_index do |(_constraint, label), j|
      frame.render_widget(
        W::Block.bordered.title(label).border_style(S.new.fg(color)), cells[j]
      )
    end
  end
end

handle = lambda do |event|
  next unless event[:type] == :key

  case event[:key]
  when "l", :right then selected = (selected + 1) % TABS.length
  when "h", :left then selected = (selected + TABS.length - 1) % TABS.length
  end
end

ExampleHelper.run(view: view, handle: handle)
