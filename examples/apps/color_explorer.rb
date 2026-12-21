# frozen_string_literal: true

# Port of ratatui examples/apps/color-explorer — named, indexed and grayscale
# colors. Press any key to quit.

require_relative "../example_helper"

S = Ratatui::Style
W = Ratatui::Widgets

NAMED = %i[black red green yellow blue magenta cyan gray
           dark_gray light_red light_green light_yellow light_blue
           light_magenta light_cyan white].freeze

def title_block(title)
  W::Block.bordered.title(title)
end

def render_named(frame, area)
  block = title_block("Named colors (fg / bg)")
  inner = block.inner(area)
  frame.render_widget(block, area)
  rows = Ratatui::Layout.vertical(Array.new(2) { Ratatui::Constraint.length(1) }).split(inner)
  rows.each_with_index do |row, line|
    cells = Ratatui::Layout.horizontal(Array.new(8) { Ratatui::Constraint.ratio(1, 8) }).split(row)
    cells.each_with_index do |cell, i|
      color = NAMED[line * 8 + i]
      frame.render_widget(W::Paragraph.new(color.to_s).style(S.new.fg(color)), cell)
    end
  end
end

def render_indexed(frame, area)
  block = title_block("Indexed colors 0-255")
  inner = block.inner(area)
  frame.render_widget(block, area)
  rows = Ratatui::Layout.vertical(Array.new(16) { Ratatui::Constraint.length(1) }).split(inner)
  rows.each_with_index do |row, r|
    cells = Ratatui::Layout.horizontal(Array.new(16) { Ratatui::Constraint.ratio(1, 16) }).split(row)
    cells.each_with_index do |cell, c|
      idx = r * 16 + c
      frame.render_widget(
        W::Paragraph.new(idx.to_s).style(S.new.bg(Ratatui::Color.indexed(idx)).fg(:white)),
        cell
      )
    end
  end
end

view = lambda do |frame|
  named, indexed = Ratatui::Layout.vertical(
    [Ratatui::Constraint.length(4), Ratatui::Constraint.fill(1)]
  ).split(frame.area)
  render_named(frame, named)
  render_indexed(frame, indexed)
end

ExampleHelper.run(view: view, quit: ->(event) { event[:type] == :key })
