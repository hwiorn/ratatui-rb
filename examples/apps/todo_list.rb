# frozen_string_literal: true

# Port of ratatui examples/apps/todo-list — a selectable todo list with a
# detail pane. ↓↑/jk move, ← unselects, →/Enter toggles status, g/G jump,
# q quits. (Tailwind palette colors approximated with named/indexed colors.)

require_relative "../example_helper"

S = Ratatui::Style
W = Ratatui::Widgets

HEADER_STYLE = S.new.fg(:white).bg(:blue)
SELECTED_STYLE = S.new.bg(:dark_gray).add_modifier(:bold)
NORMAL_BG = Ratatui::Color.indexed(235)
ALT_BG = Ratatui::Color.indexed(236)

items = [
  [:todo, "Rewrite everything with Rust!", "He tells me to rewrite the universe with Rust"],
  [:done, "Rewrite all of your TUI apps with Ratatui", "Go and replace your tui with Ratatui."],
  [:todo, "Pet your cat", "Minnak loves to be pet! Don't forget treats!"],
  [:todo, "Walk with your dog", "Max is bored, go walk with him!"],
  [:done, "Pay the bills", "Pay the train subscription!!!"],
  [:done, "Refactor list example", "If you see this, I completed this task!"],
]
state = W::ListState.new

def alt_bg(index)
  index.even? ? NORMAL_BG : ALT_BG
end

view = lambda do |frame|
  header, content, footer = Ratatui::Layout.vertical([
    Ratatui::Constraint.length(2),
    Ratatui::Constraint.fill(1),
    Ratatui::Constraint.length(1),
  ]).split(frame.area)
  list_area, item_area = Ratatui::Layout.vertical(
    Array.new(2) { Ratatui::Constraint.fill(1) }
  ).split(content)

  frame.render_widget(
    W::Paragraph.new("Ratatui Todo List Example").style(S.new.add_modifier(:bold)).alignment(:center),
    header
  )
  frame.render_widget(
    W::Paragraph.new("Use down/up to move, left to unselect, right to toggle, g/G top/bottom, q quit")
                .alignment(:center),
    footer
  )

  list_items = items.each_with_index.map do |(status, todo, _info), i|
    mark = status == :done ? " ✓ " : " ☐ "
    fg = status == :done ? :green : :gray
    W::ListItem.new(Ratatui::Span.styled("#{mark}#{todo}", S.new.fg(fg).bg(alt_bg(i))))
  end
  list = W::List.new(list_items)
                .block(W::Block.new.borders(:top).title("TODO List").border_style(HEADER_STYLE))
                .highlight_style(SELECTED_STYLE)
                .highlight_symbol(">")
                .highlight_spacing(:always)
  frame.render_stateful_widget(list, list_area, state)

  selected = state.selected
  info =
    if selected
      status, _todo, detail = items[selected]
      status == :done ? "✓ DONE: #{detail}" : "☐ TODO: #{detail}"
    else
      "Nothing selected..."
    end
  frame.render_widget(
    W::Paragraph.new(info)
                .block(W::Block.new.borders(:top).title("TODO Info").border_style(HEADER_STYLE))
                .style(S.new.fg(:gray))
                .wrap(false),
    item_area
  )
end

handle = lambda do |event|
  next unless event[:type] == :key

  case event[:key]
  when "h", :left then state.select(nil)
  when "j", :down then state.select_next
  when "k", :up then state.select_previous
  when "g", :home then state.select_first
  when "G", :end then state.select_last
  when "l", :right, :enter
    i = state.selected
    items[i][0] = items[i][0] == :done ? :todo : :done if i
  end
end

quit = ->(event) { event[:type] == :key && (event[:key] == "q" || event[:key] == :esc) }

ExampleHelper.run(view: view, handle: handle, quit: quit)
