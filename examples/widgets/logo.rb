# frozen_string_literal: true

# Port of ratatui-widgets/examples/logo.rs — the Ratatui logo.
# (ratatui uses an inline viewport; here we render full-screen. Pass "small"
# or "tiny" as the first argument to pick the size.)

require_relative "../example_helper"

W = Ratatui::Widgets

size = case ARGV[0]
       when "small" then :small
       else :tiny
       end

view = lambda do |frame|
  frame.render_widget(W::Logo.new(size), frame.area)
end

ExampleHelper.run(view: view)
