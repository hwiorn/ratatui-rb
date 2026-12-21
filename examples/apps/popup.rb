# frozen_string_literal: true

# Port of ratatui examples/apps/popup — toggle a centered popup with 'p'.

require_relative "../example_helper"

S = Ratatui::Style
W = Ratatui::Widgets

show_popup = false

view = lambda do |frame|
  instructions, content = Ratatui::Layout.vertical(
    [Ratatui::Constraint.length(1), Ratatui::Constraint.fill(1)]
  ).split(frame.area)

  frame.render_widget(
    Ratatui::Line.raw("Press 'p' to toggle popup, 'q' to quit").centered,
    instructions
  )
  frame.render_widget(W::Block.bordered.title("Content").style(S.new.bg(:blue)), content)

  if show_popup
    area = ExampleHelper.centered(frame.area, 60, 20)
    frame.render_widget(W::Clear.new, area)
    frame.render_widget(W::Paragraph.new("Lorem ipsum").block(W::Block.bordered.title("Popup")), area)
  end
end

handle = lambda do |event|
  show_popup = !show_popup if event[:type] == :key && event[:key] == "p"
end

ExampleHelper.run(view: view, handle: handle)
