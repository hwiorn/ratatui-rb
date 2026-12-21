# frozen_string_literal: true

# Port of the ratatui website "layout" example — a grid of every pairwise
# combination of constraint types, each box showing how [a, b, Min(0)] lays
# out horizontally. Press q to quit.

require_relative "../example_helper"

C = Ratatui::Constraint
S = Ratatui::Style
W = Ratatui::Widgets

EXAMPLES = [
  ["Len",   [C.length(0), C.length(2), C.length(3), C.length(6), C.length(10), C.length(15)]],
  ["Min",   [C.min(0), C.min(2), C.min(3), C.min(6), C.min(10), C.min(15)]],
  ["Max",   [C.max(0), C.max(2), C.max(3), C.max(6), C.max(10), C.max(15)]],
  ["Perc",  [C.percentage(0), C.percentage(25), C.percentage(50), C.percentage(75), C.percentage(100), C.percentage(150)]],
  ["Ratio", [C.ratio(0, 4), C.ratio(1, 4), C.ratio(2, 4), C.ratio(3, 4), C.ratio(4, 4), C.ratio(6, 4)]],
].freeze

LABELS = {
  "Len" => %w[0 2 3 6 10 15], "Min" => %w[0 2 3 6 10 15], "Max" => %w[0 2 3 6 10 15],
  "Perc" => %w[0 25 50 75 100 150], "Ratio" => %w[0:4 1:4 2:4 3:4 4:4 6:4]
}.freeze

def render_single(frame, area, c_a, c_b, label_a, label_b)
  r, b, = Ratatui::Layout.horizontal([c_a, c_b, C.min(0)]).split(area)
  frame.render_widget(W::Paragraph.new(label_a).style(S.new.bg(:red)), r)
  frame.render_widget(W::Paragraph.new(label_b).style(S.new.bg(:blue)), b)
end

def render_box(frame, area, name_a, name_b, idx_a, idx_b)
  block = W::Block.bordered.title("#{name_a}/#{name_b}").border_style(S.new.fg(:dark_gray))
  inner = block.inner(area)
  frame.render_widget(block, area)
  rows = Ratatui::Layout.vertical(Array.new(7) { C.length(1) }).split(inner)
  constraints_a = EXAMPLES[idx_a][1]
  constraints_b = EXAMPLES[idx_b][1]
  6.times do |i|
    render_single(frame, rows[i], constraints_a[i], constraints_b[i],
                  LABELS[name_a][i], LABELS[name_b][i])
  end
  frame.render_widget(W::Paragraph.new("123456789012"), rows[6])
end

view = lambda do |frame|
  text_area, examples_area, = Ratatui::Layout.vertical(
    [C.length(4), C.length(50), C.min(0)]
  ).split(frame.area)

  frame.render_widget(
    W::Paragraph.new(Ratatui::Text.new([
      Ratatui::Line.new([Ratatui::Span.styled("Horizontal Layout Example. Press q to quit",
                                              S.new.fg(:dark_gray))]).centered,
      Ratatui::Line.raw("Each line has 2 constraints, plus Min(0) to fill the remaining space."),
      Ratatui::Line.raw("E.g. the second Len/Min line is [Length(2), Min(2), Min(0)]"),
      Ratatui::Line.raw("Note: constraint labels that don't fit are truncated"),
    ])),
    text_area
  )

  rows = Ratatui::Layout.vertical(Array.new(6) { |i| i < 5 ? C.length(9) : C.min(0) }).split(examples_area)
  cells = rows[0, 5].flat_map do |row|
    Ratatui::Layout.horizontal(Array.new(6) { |i| i < 5 ? C.length(14) : C.min(0) }).split(row)[0, 5]
  end

  cell = 0
  EXAMPLES.each_with_index do |(name_a, _), idx_a|
    EXAMPLES.each_with_index do |(name_b, _), idx_b|
      render_box(frame, cells[cell], name_a, name_b, idx_a, idx_b)
      cell += 1
    end
  end
end

ExampleHelper.run(view: view)
