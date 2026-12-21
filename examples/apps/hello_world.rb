# frozen_string_literal: true

# Port of ratatui examples/apps/hello-world — draw a greeting, quit on 'q'.

require_relative "../example_helper"

message = Ratatui::Widgets::Paragraph.new("Hello World! (press 'q' to quit)")
ExampleHelper.run(view: ->(frame) { frame.render_full(message) })
