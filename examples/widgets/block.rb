# frozen_string_literal: true

# Port of ratatui-widgets/examples/block.rs — various Block styles.

require_relative "../example_helper"

S = Ratatui::Style
W = Ratatui::Widgets

view = lambda do |frame|
  top, main = Ratatui::Layout.vertical(
    [Ratatui::Constraint.length(1), Ratatui::Constraint.fill(1)]
  ).spacing(1).split(frame.area)

  left, middle, right = Ratatui::Layout.horizontal(
    Array.new(3) { Ratatui::Constraint.percentage(33) }
  ).spacing(1).split(main)

  title = Ratatui::Line.new([
    Ratatui::Span.styled("Block Widget", S.new.add_modifier(:bold)),
    Ratatui::Span.raw(" (Press 'q' to quit)"),
  ]).centered
  frame.render_widget(title, top)

  frame.render_widget(W::Block.bordered.title("Bordered block"), left)

  frame.render_widget(
    W::Block.bordered
            .style(S.new.fg(:blue).bg(:black).add_modifier(%i[bold italic]))
            .title("Styled block"),
    middle
  )

  frame.render_widget(
    W::Block.bordered
            .border_type(:rounded)
            .border_style(S.new.fg(:red))
            .title("Custom borders"),
    right
  )
end

ExampleHelper.run(view: view)
