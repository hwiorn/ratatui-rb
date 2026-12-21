# frozen_string_literal: true

# Port of ratatui-widgets/examples/tabs.rs — navigable tabs.
# Left/Right (or h/l) change tabs; q quits.

require_relative "../example_helper"

S = Ratatui::Style
W = Ratatui::Widgets

selected = 0

contents = [
  "Great terminal interfaces start with a single widget.",
  "In the terminal, we don't just render widgets; we create dreams.",
  "Render boldly, style with purpose.",
]

view = lambda do |frame|
  top, main = Ratatui::Layout.vertical(
    [Ratatui::Constraint.length(1), Ratatui::Constraint.fill(1)]
  ).spacing(1).split(frame.area)

  title = Ratatui::Line.new([
    Ratatui::Span.styled("Tabs Widget", S.new.add_modifier(:bold)),
    Ratatui::Span.raw(" (Press 'q' to quit, arrow keys to navigate tabs)"),
  ]).centered
  frame.render_widget(title, top)

  content = W::Paragraph.new(contents[selected]).alignment(:center).block(W::Block.bordered)
  frame.render_widget(content, main)

  # ratatui shifts the tabs down one row via `Offset`; we build the shifted Rect.
  tabs_area = Ratatui::Rect.new(main.x + 1, main.y, main.width - 1, 1)
  tabs = W::Tabs.new(%w[Tab1 Tab2 Tab3])
                .style(S.new.fg(:white))
                .highlight_style(S.new.fg(:magenta).bg(:black).add_modifier(:bold))
                .select(selected)
                .divider("•")
                .padding(" ", " ")
  frame.render_widget(tabs, tabs_area)
end

handle = lambda do |event|
  next unless event[:type] == :key

  case event[:key]
  when "l", :right then selected = (selected + 1) % 3
  when "h", :left then selected = (selected + 2) % 3
  end
end

ExampleHelper.run(view: view, handle: handle)
