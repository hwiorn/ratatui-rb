# frozen_string_literal: true

# Port of ratatui examples/apps/user-input — a focused text input with history.
# In Normal mode: 'e' edits, 'q' quits. In Editing mode: type text, Backspace,
# ←/→ move the cursor, Enter submits, Esc returns to Normal.

require_relative "../example_helper"

S = Ratatui::Style
W = Ratatui::Widgets

app = { input: +"", cursor: 0, mode: :normal, messages: [] }

view = lambda do |frame|
  help_area, input_area, messages_area = Ratatui::Layout.vertical([
    Ratatui::Constraint.length(1),
    Ratatui::Constraint.length(3),
    Ratatui::Constraint.min(1),
  ]).split(frame.area)

  help =
    if app[:mode] == :normal
      Ratatui::Line.new([
        Ratatui::Span.raw("Press "),
        Ratatui::Span.styled("q", S.new.add_modifier(:bold)),
        Ratatui::Span.raw(" to exit, "),
        Ratatui::Span.styled("e", S.new.add_modifier(:bold)),
        Ratatui::Span.raw(" to start editing."),
      ])
    else
      Ratatui::Line.new([
        Ratatui::Span.raw("Press "),
        Ratatui::Span.styled("Esc", S.new.add_modifier(:bold)),
        Ratatui::Span.raw(" to stop editing, "),
        Ratatui::Span.styled("Enter", S.new.add_modifier(:bold)),
        Ratatui::Span.raw(" to record the message."),
      ])
    end
  frame.render_widget(help, help_area)

  input_style = app[:mode] == :editing ? S.new.fg(:yellow) : S.new
  frame.render_widget(
    W::Paragraph.new(app[:input]).style(input_style).block(W::Block.bordered.title("Input")),
    input_area
  )
  if app[:mode] == :editing
    frame.set_cursor_position(input_area.x + 1 + app[:cursor], input_area.y + 1)
  end

  messages = app[:messages].each_with_index.map { |m, i| W::ListItem.new("#{i}: #{m}") }
  frame.render_widget(
    W::List.new(messages).block(W::Block.bordered.title("Messages")),
    messages_area
  )
end

handle = lambda do |event|
  next unless event[:type] == :key

  key = event[:key]
  if app[:mode] == :normal
    app[:mode] = :editing if key == "e"
  else
    case key
    when :enter
      app[:messages] << app[:input].dup
      app[:input] = +""
      app[:cursor] = 0
    when :backspace
      if app[:cursor].positive?
        app[:input].slice!(app[:cursor] - 1)
        app[:cursor] -= 1
      end
    when :left then app[:cursor] = [app[:cursor] - 1, 0].max
    when :right then app[:cursor] = [app[:cursor] + 1, app[:input].length].min
    when :esc then app[:mode] = :normal
    else
      if key.is_a?(String) && key.length == 1
        app[:input].insert(app[:cursor], key)
        app[:cursor] += 1
      end
    end
  end
end

# Only quit on 'q' while in Normal mode (in Editing mode 'q' is typed text).
quit = ->(event) { app[:mode] == :normal && event[:type] == :key && event[:key] == "q" }

ExampleHelper.run(view: view, handle: handle, quit: quit)
