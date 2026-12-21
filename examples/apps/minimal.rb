# frozen_string_literal: true

# Port of ratatui examples/apps/minimal — the smallest possible app.

require_relative "../example_helper"

ExampleHelper.run(view: ->(frame) { frame.render_widget("Hello World!", frame.area) })
