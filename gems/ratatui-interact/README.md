# ratatui-interact

Focus and mouse handling for [ratatui-rb](https://github.com/hwiorn/ratatui-rb),
following the
[ratatui-interact](https://github.com/Brainwires/ratatui-interact) crate.

The upstream crate carries about twenty five components. This release carries
the layer that ties them together, so an application can build its own
components on top of it:

| Class | What it does |
|-------|--------------|
| `Ratatui::Interact::FocusManager` | Keeps the components in order and knows which one has the focus |
| `Ratatui::Interact::MouseRouter` | Sends the mouse events to the component under the cursor |
| `Ratatui::Interact::Router` | Sends a key event to the focused component and a mouse event through the mouse router |

The public entrypoint also provides original Ruby `Button`, `Checkbox`,
`Select`, `ListPicker` and `TreeView` controls. They implement a small, explicit
subset of the upstream concepts, not full API parity.

Controls render with `control.render(frame_or_buffer, area)`. Button callbacks
take no arguments; Checkbox callbacks receive a boolean; Select/ListPicker
callbacks receive the activated item. List navigation uses Up/Down and Enter.
Tree nodes are `{ label: String, children: Array }` hashes; Right/Left expands
and collapses branches and Up/Down moves through visible nodes.
`Menu` is a vertical action list with the ListPicker API. `Dialog.new(message,
choices: [...])` handles Left/Right, Enter and Esc; inspect `status` and
`result` after handling input. These are minimal controls, not the upstream
component set in full.

## Installation

```sh
gem install ratatui-interact
```

This gem is pure Ruby, so installing it needs no Rust toolchain. It works
with the published ratatui-rb 0.3.0 and newer, because it only needs the
public API of the core library. The extension itself needs no compiler, but
source installation of ratatui-rb still requires its native toolchain.

## Usage

A component is anything that answers `handle_key` and `handle_mouse`.

```ruby
require "ratatui"
require "ratatui/interact"

class Counter
  attr_reader :count

  def initialize
    @count = 0
  end

  def handle_key(event)
    return false unless event[:type] == :key

    @count += 1 if event[:key] == "+"
    true
  end

  def handle_mouse(event)
    return false unless event[:type] == :mouse && event[:action] == :down

    @count += 1
    true
  end
end

router = Ratatui::Interact::Router.new
counter = Counter.new
router.focus.register(counter)
router.mouse.add(counter, Ratatui::Rect.new(0, 0, 10, 3))

router.handle({ type: :key, key: "+" })
counter.count # => 1
```

The focus manager follows the behaviour of the upstream crate: the first
registered component takes the focus, `focus_next` and `focus_previous` move
the focus in a circle, and removing the focused component keeps the focus on
the same index.

The mouse router captures the mouse on a press, so the drag and the release
reach the component that took the press even when the cursor moves away.

## Testing

```ruby
focus = Ratatui::Interact::FocusManager.new
focus.register_all(%i[a b c])
focus.focus_next
focus.current # => :b
```

## License

[MIT](LICENSE) © 2026 Tim Lee.

The focus behaviour follows the ratatui-interact crate, which is published
under the MIT license.
