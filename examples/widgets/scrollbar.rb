# frozen_string_literal: true

# Port of ratatui-widgets/examples/scrollbar.rs — vertical + horizontal
# scrollbars over a scrolling paragraph. Arrows/hjkl scroll; q quits.
# (Custom scrollbar symbols are not bound; the default symbols + styles are used.)

require_relative "../example_helper"

S = Ratatui::Style
W = Ratatui::Widgets

vertical = W::ScrollbarState.new(100)
horizontal = W::ScrollbarState.new(100)

view = lambda do |frame|
  top, main = Ratatui::Layout.vertical(
    [Ratatui::Constraint.length(1), Ratatui::Constraint.fill(1)]
  ).spacing(1).split(frame.area)

  title = Ratatui::Line.new([
    Ratatui::Span.styled("Scrollbar Widget", S.new.add_modifier(:bold)),
    Ratatui::Span.raw(" (Press 'q' to quit, arrow keys to scroll)"),
  ]).centered
  frame.render_widget(title, top)

  content = Ratatui::Text.new([
    Ratatui::Line.raw("This is a paragraph with a vertical and horizontal scrollbar."),
    Ratatui::Line.raw("Lorem ipsum dolor sit amet, consectetur adipiscing elit. " * 10),
    Ratatui::Line.new([
      Ratatui::Span.styled("Horizontal: ", S.new.add_modifier(:bold)),
      Ratatui::Span.styled(horizontal.get_position.to_s, S.new.fg(:yellow)),
    ]),
    Ratatui::Line.new([
      Ratatui::Span.styled("Vertical: ", S.new.add_modifier(:bold)),
      Ratatui::Span.styled(vertical.get_position.to_s, S.new.fg(:yellow)),
    ]),
  ])
  frame.render_widget(
    W::Paragraph.new(content).scroll(vertical.get_position, horizontal.get_position),
    main
  )

  frame.render_stateful_widget(
    W::Scrollbar.new(:vertical_right),
    main.inner(Ratatui::Margin.new(0, 1)),
    vertical
  )
  frame.render_stateful_widget(
    W::Scrollbar.new(:horizontal_bottom)
                .track_style(S.new.fg(:yellow))
                .begin_style(S.new.fg(:green))
                .end_style(S.new.fg(:red)),
    main.inner(Ratatui::Margin.new(1, 0)),
    horizontal
  )
end

handle = lambda do |event|
  next unless event[:type] == :key

  case event[:key]
  when "j", :down then vertical.next
  when "k", :up then vertical.prev
  when "l", :right then horizontal.next
  when "h", :left then horizontal.prev
  end
end

ExampleHelper.run(view: view, handle: handle)
