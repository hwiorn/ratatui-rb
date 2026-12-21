# frozen_string_literal: true

# Port of ratatui-widgets/examples/list.rs — a selectable list and a
# bottom-to-top list. j/k or arrows navigate; q quits.

require_relative "../example_helper"

S = Ratatui::Style
W = Ratatui::Widgets

list_state = W::ListState.new
list_state.select(0)

view = lambda do |frame|
  top, first, second = Ratatui::Layout.vertical([
    Ratatui::Constraint.length(1),
    Ratatui::Constraint.fill(1),
    Ratatui::Constraint.fill(1),
  ]).spacing(1).split(frame.area)

  title = Ratatui::Line.new([
    Ratatui::Span.styled("List Widget", S.new.add_modifier(:bold)),
    Ratatui::Span.raw(" (Press 'q' to quit and arrow keys to navigate)"),
  ]).centered
  frame.render_widget(title, top)

  items = ["Item 1", "Item 2", "Item 3", "Item 4"].map { |s| W::ListItem.new(s) }
  list = W::List.new(items)
                .style(S.new.fg(:white))
                .highlight_style(S.new.add_modifier(:reversed))
                .highlight_symbol("> ")
  frame.render_stateful_widget(list, first, list_state)

  conversation = [
    "[Remy]: I'm building one now.\nIt even supports multiline text!",
    "[Gusteau]: With enough passion, yes.",
    "[Remy]: But can anyone build a TUI in Rust?",
    "[Gusteau]: Anyone can cook!",
  ].map { |s| W::ListItem.new(s) }
  bottom = W::List.new(conversation)
                  .style(S.new.fg(:white))
                  .highlight_style(S.new.fg(:yellow).add_modifier(:italic))
                  .highlight_symbol(Ratatui::Span.styled("> ", S.new.fg(:red)))
                  .scroll_padding(1)
                  .direction(:bottom_to_top)
                  .repeat_highlight_symbol(true)
  bottom_state = W::ListState.new
  bottom_state.select_first
  frame.render_stateful_widget(bottom, second, bottom_state)
end

handle = lambda do |event|
  next unless event[:type] == :key

  case event[:key]
  when "j", :down then list_state.select_next
  when "k", :up then list_state.select_previous
  end
end

ExampleHelper.run(view: view, handle: handle)
