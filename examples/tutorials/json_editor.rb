# frozen_string_literal: true

# Port of the ratatui "json-editor" tutorial — a small modal editor that builds
# a JSON object out of key/value pairs.
#   Main screen:    (e) start a new pair, (q) ask to quit
#   Editing popup:  type the key, Tab/Enter switch to the value, Enter saves,
#                   Esc cancels, Backspace deletes
#   Exiting screen: (y) print the JSON and quit, (n)/(q) quit without printing
# The JSON is printed to stdout after the terminal is restored.

require "json"
require_relative "../example_helper"

C = Ratatui::Constraint
S = Ratatui::Style
W = Ratatui::Widgets

state = {
  key_input: "", value_input: "", pairs: {},
  current_screen: :main, currently_editing: nil, print: false
}

def navigation_spans(state)
  mode =
    case state[:current_screen]
    when :main then Ratatui::Span.styled("Normal Mode", S.new.fg(:green))
    when :editing then Ratatui::Span.styled("Editing Mode", S.new.fg(:yellow))
    when :exiting then Ratatui::Span.styled("Exiting", S.new.fg(:light_red))
    end
  editing =
    case state[:currently_editing]
    when :key then Ratatui::Span.styled("Editing Json Key", S.new.fg(:green))
    when :value then Ratatui::Span.styled("Editing Json Value", S.new.fg(:light_green))
    else Ratatui::Span.styled("Not Editing Anything", S.new.fg(:dark_gray))
    end
  [mode, Ratatui::Span.styled(" | ", S.new.fg(:white)), editing]
end

def render_editing_popup(frame, state)
  area = ExampleHelper.centered(frame.area, 60, 25)
  frame.render_widget(W::Clear.new, area)
  frame.render_widget(
    W::Block.new.title("Enter a new key-value pair").style(S.new.bg(:dark_gray)), area
  )
  halves = Ratatui::Layout.horizontal([C.percentage(50), C.percentage(50)])
                          .margin(1).split(area)
  active = S.new.bg(:light_yellow).fg(:black)
  key_block = W::Block.bordered.title("Key")
  key_block = key_block.style(active) if state[:currently_editing] == :key
  value_block = W::Block.bordered.title("Value")
  value_block = value_block.style(active) if state[:currently_editing] == :value
  frame.render_widget(W::Paragraph.new(state[:key_input]).block(key_block), halves[0])
  frame.render_widget(W::Paragraph.new(state[:value_input]).block(value_block), halves[1])
end

view = lambda do |frame|
  rows = Ratatui::Layout.vertical([C.length(3), C.min(1), C.length(3)]).split(frame.area)

  frame.render_widget(
    W::Paragraph.new(Ratatui::Text.new([Ratatui::Line.new([
      Ratatui::Span.styled("Create New Json", S.new.fg(:green)),
    ])])).block(W::Block.bordered),
    rows[0]
  )

  items = state[:pairs].map do |key, value|
    W::ListItem.new(Ratatui::Line.new([
      Ratatui::Span.styled(format("%-25s : %s", key, value), S.new.fg(:yellow)),
    ]))
  end
  frame.render_widget(W::List.new(items), rows[1])

  footer = Ratatui::Layout.horizontal([C.percentage(50), C.percentage(50)]).split(rows[2])
  frame.render_widget(
    W::Paragraph.new(Ratatui::Line.new(navigation_spans(state))).block(W::Block.bordered),
    footer[0]
  )
  hint =
    if state[:current_screen] == :editing
      "(ESC) to cancel/(Tab) to switch boxes/enter to complete"
    else
      "(q) to quit / (e) to make new pair"
    end
  frame.render_widget(
    W::Paragraph.new(Ratatui::Line.new([Ratatui::Span.styled(hint, S.new.fg(:red))]))
                .block(W::Block.bordered),
    footer[1]
  )

  render_editing_popup(frame, state) if state[:currently_editing]

  if state[:current_screen] == :exiting
    frame.render_widget(W::Clear.new, frame.area)
    frame.render_widget(
      W::Paragraph.new(Ratatui::Text.new([Ratatui::Line.new([
        Ratatui::Span.styled("Would you like to output the buffer as json? (y/n)", S.new.fg(:red)),
      ])])).block(W::Block.new.title("Y/N").style(S.new.bg(:dark_gray))).wrap(true),
      ExampleHelper.centered(frame.area, 60, 25)
    )
  end
end

def save_pair(state)
  state[:pairs][state[:key_input]] = state[:value_input]
  state[:key_input] = ""
  state[:value_input] = ""
  state[:currently_editing] = nil
end

def edit_main(state, key)
  case key
  when "e" then state[:current_screen] = :editing; state[:currently_editing] = :key
  when "q" then state[:current_screen] = :exiting
  end
end

def edit_typing(state, key)
  target = state[:currently_editing] == :key ? :key_input : :value_input
  case key
  when :enter
    if state[:currently_editing] == :key
      state[:currently_editing] = :value
    else
      save_pair(state)
      state[:current_screen] = :main
    end
  when :backspace then state[target] = state[target][0...-1] || ""
  when :esc then state[:current_screen] = :main; state[:currently_editing] = nil
  when :tab then state[:currently_editing] = state[:currently_editing] == :key ? :value : :key
  when ->(k) { k.is_a?(String) && k.length == 1 } then state[target] += key
  end
end

handle = lambda do |event|
  next unless event[:type] == :key

  case state[:current_screen]
  when :main then edit_main(state, event[:key])
  when :editing then edit_typing(state, event[:key])
  end
end

quit = lambda do |event|
  next false unless event[:type] == :key && state[:current_screen] == :exiting

  case event[:key]
  when "y" then state[:print] = true
  when "n", "q" then true
  else false
  end
end

ExampleHelper.run(view: view, handle: handle, quit: quit)
puts state[:pairs].to_json if state[:print]
