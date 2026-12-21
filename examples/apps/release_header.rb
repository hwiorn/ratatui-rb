# frozen_string_literal: true

# Port of ratatui examples/apps/release-header — a release banner with the
# Ratatui logo and a menu. (Simplified: ratatui's fixed inline viewport, the
# rows() iterator and the per-letter rainbow shadow are not bound, so this
# renders full-screen with a solid background and the small logo.)

require_relative "../example_helper"

S = Ratatui::Style
W = Ratatui::Widgets

FG = Ratatui::Color.rgb(246, 214, 187)
BG = Ratatui::Color.rgb(20, 20, 50)
BORDER = Ratatui::Color.rgb(255, 255, 160)
MAIN_DISHES = ["> ratatui", "> ratatui-core", "> ratatui-widgets", "> ratatui-macros"].freeze
BACKENDS = ["> ratatui-crossterm", "> ratatui-termion", "> ratatui-termina", "> ratatui-termwiz"].freeze

view = lambda do |frame|
  # Solid background.
  frame.render_widget(W::Fill.new(" ").style(S.new.fg(FG).bg(BG)), frame.area)

  center = ExampleHelper.centered(frame.area, 80, 60)
  logo_area, menu_area = Ratatui::Layout.horizontal(
    [Ratatui::Constraint.length(29), Ratatui::Constraint.fill(1)]
  ).spacing(2).split(center)

  logo_rows = Ratatui::Layout.vertical(
    [Ratatui::Constraint.length(2), Ratatui::Constraint.length(1)]
  ).split(logo_area)
  frame.render_widget(W::Logo.small, logo_rows[0])
  frame.render_widget(
    Ratatui::Line.new([Ratatui::Span.styled("v0.30.1 — Bryndza", S.new.fg(FG).add_modifier(:bold))]),
    logo_rows[1]
  )

  menu = Ratatui::Text.new(
    [Ratatui::Line.new([Ratatui::Span.styled("Main dishes", S.new.add_modifier(:bold))])] +
      MAIN_DISHES.map { |d| Ratatui::Line.raw(d) } +
      [Ratatui::Line.new([Ratatui::Span.styled("Backends", S.new.add_modifier(:bold))])] +
      BACKENDS.map { |d| Ratatui::Line.raw(d) }
  )
  frame.render_widget(
    W::Paragraph.new(menu).block(W::Block.bordered.border_style(S.new.fg(BORDER)).title("Menu")),
    menu_area
  )
end

ExampleHelper.run(view: view)
