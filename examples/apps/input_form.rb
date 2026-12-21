# frozen_string_literal: true

# Port of ratatui examples/apps/input-form — a small focusable form. Tab moves
# focus, type to edit, Backspace deletes, Enter submits, Esc cancels. (The Age
# field only accepts digits.)

require_relative "../example_helper"

S = Ratatui::Style
W = Ratatui::Widgets

app = {
  focus: 0,
  fields: [
    { label: "First Name", value: +"", digits: false },
    { label: "Last Name", value: +"", digits: false },
    { label: "Age", value: +"", digits: true },
  ],
}

view = lambda do |frame|
  rows = Ratatui::Layout.vertical(Array.new(3) { Ratatui::Constraint.length(1) }).split(frame.area)
  app[:fields].each_with_index do |field, i|
    focused = i == app[:focus]
    prefix = "#{field[:label]}: "
    style = focused ? S.new.add_modifier(:bold).fg(:yellow) : S.new
    frame.render_widget(
      Ratatui::Line.new([
        Ratatui::Span.styled(prefix, S.new.add_modifier(:bold)),
        Ratatui::Span.styled(field[:value], style),
      ]),
      rows[i]
    )
    if focused
      frame.set_cursor_position(rows[i].x + prefix.length + field[:value].length, rows[i].y)
    end
  end
end

handle = lambda do |event|
  next unless event[:type] == :key

  field = app[:fields][app[:focus]]
  case event[:key]
  when :tab then app[:focus] = (app[:focus] + 1) % app[:fields].length
  when :backspace then field[:value].slice!(-1) unless field[:value].empty?
  else
    key = event[:key]
    if key.is_a?(String) && key.length == 1
      ok = field[:digits] ? key.match?(/\d/) : true
      field[:value] << key if ok
    end
  end
end

quit = ->(event) { event[:type] == :key && %i[enter esc].include?(event[:key]) }

ExampleHelper.run(view: view, handle: handle, quit: quit)
