# frozen_string_literal: true

# Port of ratatui examples/apps/scrollbar — a vertical and a horizontal
# scrollbar over scrolling text. h/j/k/l or arrows scroll; q quits.
# (ratatui's custom begin/end symbols need a 'static &str and are omitted.)

require_relative "../example_helper"

S = Ratatui::Style
W = Ratatui::Widgets

LINES = 100
app = {
  v: 0, h: 0,
  v_state: W::ScrollbarState.new(LINES),
  h_state: W::ScrollbarState.new(LINES),
}

TEXT = Array.new(LINES) { |i| "Line #{i}: " + ("Lorem ipsum dolor sit amet. " * 3) }

view = lambda do |frame|
  title, body = Ratatui::Layout.vertical(
    [Ratatui::Constraint.length(1), Ratatui::Constraint.fill(1)]
  ).split(frame.area)

  frame.render_widget(
    Ratatui::Line.new([Ratatui::Span.styled("Use h j k l or arrows to scroll, q to quit",
                                            S.new.add_modifier(:bold))]).centered,
    title
  )

  text = Ratatui::Text.new(TEXT.map { |l| Ratatui::Line.raw(l) })
  frame.render_widget(
    W::Paragraph.new(text)
                .style(S.new.fg(:gray))
                .block(W::Block.bordered.title("Scrollable"))
                .scroll(app[:v], app[:h]),
    body
  )
  frame.render_stateful_widget(
    W::Scrollbar.new(:vertical_right), body.inner(Ratatui::Margin.new(0, 1)), app[:v_state]
  )
  frame.render_stateful_widget(
    W::Scrollbar.new(:horizontal_bottom), body.inner(Ratatui::Margin.new(1, 0)), app[:h_state]
  )
end

handle = lambda do |event|
  next unless event[:type] == :key

  case event[:key]
  when "j", :down then app[:v] += 1
  when "k", :up then app[:v] = [app[:v] - 1, 0].max
  when "l", :right then app[:h] += 1
  when "h", :left then app[:h] = [app[:h] - 1, 0].max
  end
  app[:v_state].position(app[:v])
  app[:h_state].position(app[:h])
end

ExampleHelper.run(view: view, handle: handle)
