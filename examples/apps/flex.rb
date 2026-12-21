# frozen_string_literal: true

# Port of ratatui examples/apps/flex — a tabbed demo of the Flex layout modes
# and how they distribute space between fixed-size items. h/l switch tabs,
# +/- adjust spacing, q quits.

require_relative "../example_helper"

C = Ratatui::Constraint
S = Ratatui::Style
W = Ratatui::Widgets

FLEXES = %i[legacy start end center space_between space_evenly space_around].freeze

# Each row demonstrates the flex mode over a different set of constraints.
ROWS = [
  [[C.length(20), "Len(20)"], [C.length(20), "Len(20)"]],
  [[C.length(20), "Len(20)"], [C.percentage(20), "20%"], [C.length(20), "Len(20)"]],
  [[C.length(10), "Len(10)"], [C.max(20), "Max(20)"], [C.min(10), "Min(10)"]],
].freeze

selected = 0
spacing = 0

view = lambda do |frame|
  flex = FLEXES[selected]
  tabs_area, demo = Ratatui::Layout.vertical([C.length(1), C.fill(1)]).split(frame.area)

  frame.render_widget(
    W::Tabs.new(FLEXES.map(&:to_s)).select(selected)
           .highlight_style(S.new.fg(:cyan).add_modifier(:bold)).divider("|"),
    tabs_area
  )

  rows = Ratatui::Layout.vertical(Array.new(ROWS.length) { C.length(3) }).split(demo)
  ROWS.each_with_index do |pairs, i|
    cells = Ratatui::Layout.horizontal(pairs.map(&:first)).flex(flex).spacing(spacing).split(rows[i])
    cells.each_with_index do |cell, j|
      label = pairs[j] ? pairs[j][1] : ""
      frame.render_widget(W::Block.bordered.title(label).border_style(S.new.fg(:cyan)), cell)
    end
  end
end

handle = lambda do |event|
  next unless event[:type] == :key

  case event[:key]
  when "l", :right then selected = (selected + 1) % FLEXES.length
  when "h", :left then selected = (selected + FLEXES.length - 1) % FLEXES.length
  when "+" then spacing += 1
  when "-" then spacing = [spacing - 1, 0].max
  end
end

ExampleHelper.run(view: view, handle: handle)
