# frozen_string_literal: true

# Port of ratatui examples/apps/hello-world — draw a greeting, quit on 'q'.

require_relative "../example_helper"

ExampleHelper.run(
  view: ->(frame) { frame.render_widget(Ratatui::Widgets::Paragraph.new("Hello World! (press 'q' to quit)"), frame.area) }
)
