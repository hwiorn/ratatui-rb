# JSON Editor

This tutorial covers building a more complex application with multiple screens, modal dialogs, and careful state management. You will create a JSON editor that lets users build key-value pairs and output the result as JSON.

## What you'll build

A three-screen application:

1. **Main screen** — displays accumulated key-value pairs and prompts for actions
2. **Editing screen** — a modal dialog for entering key and value
3. **Exit confirmation screen** — asks whether to print the JSON before quitting

The app demonstrates:

- Multiple screens and a state machine
- Modal dialogs overlaid on the main view
- Distinct event handling per screen
- Structured state management
- Clearing and overlaying widgets

## Prerequisites

- Ruby 3.1+ installed
- The `ratatui` gem installed (see [Installation](../installation.md))
- Familiarity with [Counter App](counter-app.md)

## The complete code

```ruby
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
```

Save this as `json_editor.rb` and run:

```sh
ruby json_editor.rb
```

## Breaking it down

### State structure

```ruby
state = {
  key_input: "", value_input: "", pairs: {},
  current_screen: :main, currently_editing: nil, print: false
}
```

The state tracks:

- **Input fields**: `key_input` and `value_input` are buffers as the user types
- **Accumulated data**: `pairs` is a hash of user-entered key-value pairs
- **Navigation**: `current_screen` is the mode (`:main`, `:editing`, or `:exiting`)
- **Focus**: `currently_editing` tracks which field is active (`:key` or `:value`)
- **Exit action**: `print` is set when the user chooses to output JSON

### Screen state machine

The app uses `current_screen` to switch between three modes:

1. **`:main`** — display pairs, wait for "e" (edit) or "q" (quit)
2. **`:editing`** — two-field modal for entering a key-value pair
3. **`:exiting`** — confirmation dialog asking whether to output JSON

Event handling branches on the current screen:

```ruby
case state[:current_screen]
when :main then edit_main(state, event[:key])
when :editing then edit_typing(state, event[:key])
end
```

### The view

The view is branched and conditional:

```ruby
view = lambda do |frame|
  # Always render: header (3 rows) + pairs list (flexible) + footer (3 rows)
  rows = Ratatui::Layout.vertical([C.length(3), C.min(1), C.length(3)]).split(frame.area)

  # Render main content...

  # Show editing modal only if currently editing
  render_editing_popup(frame, state) if state[:currently_editing]

  # Replace entire screen with exit confirmation if exiting
  if state[:current_screen] == :exiting
    frame.render_widget(W::Clear.new, frame.area)
    # ... render exit dialog
  end
end
```

Key rendering techniques:

- **Vertical layout**: The main view is split into header, list, and footer
- **Horizontal layout**: The footer is split into two halves (mode indicator and hint)
- **Conditional rendering**: The modal and exit screen only render when appropriate
- **Clear widget**: `W::Clear.new` clears a region before drawing new content, used to hide everything behind the modal/dialog
- **Centered regions**: The `ExampleHelper.centered` method places dialogs in the middle of the screen

### Modal dialog

```ruby
def render_editing_popup(frame, state)
  area = ExampleHelper.centered(frame.area, 60, 25)  # 60% wide, 25% tall, centered
  frame.render_widget(W::Clear.new, area)             # Clear the background
  frame.render_widget(
    W::Block.new.title("Enter a new key-value pair").style(S.new.bg(:dark_gray)), area
  )
  halves = Ratatui::Layout.horizontal([C.percentage(50), C.percentage(50)])
                          .margin(1).split(area)

  # Highlight the active field
  active = S.new.bg(:light_yellow).fg(:black)
  key_block = W::Block.bordered.title("Key")
  key_block = key_block.style(active) if state[:currently_editing] == :key

  # ... render the two input fields
end
```

The modal:

1. Calculates a centered rectangle (60% wide, 25% tall)
2. Clears it with `W::Clear.new`
3. Draws a background block
4. Splits the interior into left and right halves (50% each with 1-cell margin)
5. Highlights the active field by changing its block style to bright yellow
6. Renders the input text in each field

### Text input handling

```ruby
def edit_typing(state, key)
  target = state[:currently_editing] == :key ? :key_input : :value_input
  case key
  when :enter
    if state[:currently_editing] == :key
      state[:currently_editing] = :value  # Move to value field
    else
      save_pair(state)  # Save the pair and return to main
      state[:current_screen] = :main
    end
  when :backspace then state[target] = state[target][0...-1] || ""  # Remove last char
  when :esc then state[:current_screen] = :main; state[:currently_editing] = nil  # Cancel
  when :tab then state[:currently_editing] = state[:currently_editing] == :key ? :value : :key  # Switch field
  when ->(k) { k.is_a?(String) && k.length == 1 } then state[target] += key  # Append character
  end
end
```

Each key press either:

- **Enter**: Move to the next field or save the pair
- **Backspace**: Remove the last character (Ruby's `[0...-1]` slices all but the last char)
- **Escape**: Cancel and return to main screen
- **Tab**: Switch between fields
- **Single character**: Append to the active field

The last case uses a lambda `-> { ... }` as a pattern in the case statement, matching any single-character key.

### Exiting the application

The `quit` lambda is only called once per event and returns `true` to exit:

```ruby
quit = lambda do |event|
  next false unless event[:type] == :key && state[:current_screen] == :exiting

  case event[:key]
  when "y" then state[:print] = true
  when "n", "q" then true  # Exit the loop
  else false  # Stay in exit screen
  end
end
```

The app can only exit from the `:exiting` screen. Pressing "y" sets the print flag and exits; "n" or "q" exits without printing.

After the loop exits, the print statement is executed:

```ruby
puts state[:pairs].to_json if state[:print]
```

## Key patterns

- **Multi-screen state machines**: Use an enum-like state to track which screen is active
- **Event branching**: Handle events differently per screen
- **Modal dialogs**: Clear the background, center the dialog, render on top
- **Conditional UI**: Show/hide widgets based on state (editing popup, exit dialog)
- **Focus management**: Track which field is active and highlight it
- **Text buffers**: Accumulate user input in state, update on each keystroke
- **Deferred output**: Collect state during interaction, print structured output after exit

## Running with synthetic events

Test the editing flow:

```sh
RATATUI_RB_SCRIPT="e,h,e,l,l,o,tab,w,o,r,l,d,enter,e,f,o,o,tab,b,a,r,enter,q,y" ruby json_editor.rb
```

This creates a key-value pair ("hello" → "world"), then another ("foo" → "bar"), then exits and prints the JSON.

## See also

- [Counter App tutorial](counter-app.md) — simpler state and event handling
- [Event Handling](../concepts/event-handling.md) — all available event types
- [Widgets](../concepts/widgets.md) — `Block`, `List`, `Paragraph`, `Clear`, `Layout`
- [Rendering](../concepts/rendering.md) — the draw loop and immediate-mode pattern
