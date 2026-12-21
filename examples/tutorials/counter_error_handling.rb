# frozen_string_literal: true

# Port of the ratatui "counter-app-error-handling" tutorial — the basic counter
# plus a deliberate error path: incrementing past 2 raises "counter overflow",
# which propagates out of the loop, restores the terminal, and prints the error
# (mirroring color_eyre's report). Left decrements, Right increments, q quits.

require_relative "../example_helper"

S = Ratatui::Style
W = Ratatui::Widgets

state = { counter: 0 }

view = lambda do |frame|
  title = Ratatui::Line.new([Ratatui::Span.styled(" Counter App Tutorial ", S.new.add_modifier(:bold))]).centered
  instructions = Ratatui::Line.new([
    Ratatui::Span.raw(" Decrement "),
    Ratatui::Span.styled("<Left>", S.new.fg(:blue).add_modifier(:bold)),
    Ratatui::Span.raw(" Increment "),
    Ratatui::Span.styled("<Right>", S.new.fg(:blue).add_modifier(:bold)),
    Ratatui::Span.raw(" Quit "),
    Ratatui::Span.styled("<Q> ", S.new.fg(:blue).add_modifier(:bold)),
  ]).centered

  block = W::Block.bordered.title(title).title_bottom(instructions).border_type(:thick)
  counter_text = Ratatui::Text.new([Ratatui::Line.new([
    Ratatui::Span.raw("Value: "),
    Ratatui::Span.styled(state[:counter].to_s, S.new.fg(:yellow)),
  ])])
  frame.render_widget(W::Paragraph.new(counter_text).centered.block(block), frame.area)
end

handle = lambda do |event|
  next unless event[:type] == :key

  case event[:key]
  when :left then state[:counter] -= 1
  when :right
    state[:counter] += 1
    raise "counter overflow" if state[:counter] > 2
  end
end

begin
  ExampleHelper.run(view: view, handle: handle)
rescue RuntimeError => e
  warn(e.message)
  exit(1)
end
