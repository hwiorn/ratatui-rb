# frozen_string_literal: true

# Port of ratatui-widgets/examples/paragraph.rs — centered and wrapped text.
# (ratatui's `Masked` text is approximated with asterisks — Masked is not bound.)

require_relative "../example_helper"

S = Ratatui::Style
W = Ratatui::Widgets

def recipe_lines(width)
  short = "Slice, layer, and bake the vegetables. "
  long = short * (width / short.length + 2)
  [
    Ratatui::Line.raw("Recipe: Ratatouille"),
    Ratatui::Line.new([Ratatui::Span.styled("Ingredients:", S.new.add_modifier(:bold))]),
    Ratatui::Line.new([
      Ratatui::Span.raw("Bell Peppers"),
      Ratatui::Span.styled(", Eggplant", S.new.add_modifier(:italic)),
      Ratatui::Span.styled(", Tomatoes", S.new.add_modifier(:bold)),
      Ratatui::Span.raw(", Onion"),
    ]),
    Ratatui::Line.new([
      Ratatui::Span.styled("Secret Ingredient: ", S.new.add_modifier(:underlined)),
      Ratatui::Span.styled("*****************", S.new.fg(:red)),
    ]),
    Ratatui::Line.new([Ratatui::Span.styled("Instructions:", S.new.fg(:yellow).add_modifier(:bold))]),
    Ratatui::Line.new([Ratatui::Span.styled(long, S.new.fg(:green).add_modifier(:italic))]),
  ]
end

view = lambda do |frame|
  top, main = Ratatui::Layout.vertical(
    [Ratatui::Constraint.length(1), Ratatui::Constraint.fill(1)]
  ).spacing(1).split(frame.area)

  first, second = Ratatui::Layout.horizontal(
    Array.new(2) { Ratatui::Constraint.percentage(50) }
  ).spacing(1).split(main)

  title = Ratatui::Line.new([
    Ratatui::Span.styled("Paragraph Widget", S.new.add_modifier(:bold)),
    Ratatui::Span.raw(" (Press 'q' to quit)"),
  ]).centered
  frame.render_widget(title, top)

  centered = W::Paragraph.new("Centered text\nwith multiple lines.\nCheck out the recipe!")
                         .style(S.new.fg(:white))
                         .alignment(:center)
  frame.render_widget(centered, first)

  wrapped = W::Paragraph.new(Ratatui::Text.new(recipe_lines(second.width)))
                        .style(S.new.fg(:white))
                        .scroll(0, 0)
                        .wrap(true)
  frame.render_widget(wrapped, second)
end

ExampleHelper.run(view: view)
