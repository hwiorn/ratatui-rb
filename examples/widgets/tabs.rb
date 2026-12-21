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

layout = Ratatui::Layout.vertical([1, Ratatui::Constraint.fill(1)]).spacing(1)
title = Ratatui::Line.new([
  Ratatui::Span.styled("Tabs Widget", S.new.add_modifier(:bold)),
  " (Press 'q' to quit, arrow keys to navigate tabs)",
]).centered
pages = contents.map { |text| W::Paragraph.new(text).alignment(:center).block(W::Block.bordered) }
tabs = W::Tabs.new(%w[Tab1 Tab2 Tab3])
              .style(S.new.fg(:white))
              .highlight_style(S.new.fg(:magenta).bg(:black).add_modifier(:bold))
              .divider("•").padding(" ", " ")
views = pages.each_index.map { |index| tabs.select(index) }

view = lambda do |frame|
  top, main = layout.split(frame.area)
  frame.render_widget(title, top)
  frame.render_widget(pages[selected], main)
  next if main.width < 2 || main.height.zero?

  tabs_area = Ratatui::Rect.new(main.x + 1, main.y, main.width - 1, 1)
  frame.render_widget(views[selected], tabs_area)
end

handle = lambda do |event|
  next unless event[:type] == :key

  case event[:key]
  when "l", :right then selected = (selected + 1) % 3
  when "h", :left then selected = (selected + 2) % 3
  end
end

ExampleHelper.run(view: view, handle: handle)
