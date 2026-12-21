# frozen_string_literal: true

# Port of the ratatui "hello-ratatui" tutorial — the smallest possible app:
# render the text "hello world" and quit on the next key press.

require_relative "../example_helper"

W = Ratatui::Widgets

view = lambda do |frame|
  frame.render_widget(W::Paragraph.new("hello world"), frame.area)
end

# Any key quits (the tutorial breaks the loop on the first key press).
ExampleHelper.run(view: view, quit: ->(event) { event[:type] == :key })
