# frozen_string_literal: true

# Port of the ratatui "quickstart" tutorial — a centered, yellow greeting inside
# a bordered "Welcome" block. The original sleeps for 5 seconds; here any key
# (or q) quits.

require_relative "../example_helper"

S = Ratatui::Style
W = Ratatui::Widgets

view = lambda do |frame|
  frame.render_widget(
    W::Paragraph.new("Hello, Ratatui! 🐭")
                .centered
                .style(S.new.fg(:yellow))
                .block(W::Block.bordered.title("Welcome")),
    frame.area
  )
end

ExampleHelper.run(view: view, quit: ->(event) { event[:type] == :key })
