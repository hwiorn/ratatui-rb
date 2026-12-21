# frozen_string_literal: true

# Port of ratatui examples/apps/colors-rgb — an animated full-RGB gradient drawn
# with half-block characters (two vertical pixels per cell), plus an FPS line.
# (Frame#count is not bound, so a tick counter drives the animation.)

require_relative "../example_helper"

S = Ratatui::Style
W = Ratatui::Widgets

state = { frame: 0, last: Time.now, fps: 0.0, frames: 0 }

def cell_color(x, y, frame)
  r = (x * 255 / 64) % 256
  g = (y * 255 / 32) % 256
  b = ((x + y + frame) * 4) % 256
  Ratatui::Color.rgb(r, g, b)
end

view = lambda do |frame_obj|
  top, main = Ratatui::Layout.vertical(
    [Ratatui::Constraint.length(1), Ratatui::Constraint.fill(1)]
  ).split(frame_obj.area)

  frame_obj.render_widget(
    Ratatui::Line.new([
      Ratatui::Span.styled("colors-rgb", S.new.add_modifier(:bold)),
      Ratatui::Span.raw(format("  %.1f fps  (press 'q' to quit)", state[:fps])),
    ]),
    top
  )

  width = main.width
  height = main.height
  f = state[:frame]
  lines = (0...height).map do |row|
    spans = (0...width).map do |col|
      top_color = cell_color(col, row * 2, f)
      bottom_color = cell_color(col, row * 2 + 1, f)
      Ratatui::Span.styled("▀", S.new.fg(top_color).bg(bottom_color))
    end
    Ratatui::Line.new(spans)
  end
  frame_obj.render_widget(W::Paragraph.new(Ratatui::Text.new(lines)), main)
end

tick = lambda do
  state[:frame] += 1
  state[:frames] += 1
  now = Time.now
  if now - state[:last] >= 1.0
    state[:fps] = state[:frames] / (now - state[:last])
    state[:frames] = 0
    state[:last] = now
  end
end

ExampleHelper.run(view: view, tick: tick)
