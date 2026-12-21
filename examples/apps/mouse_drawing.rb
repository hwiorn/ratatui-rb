# frozen_string_literal: true

# Port of ratatui examples/apps/mouse-drawing — click and drag the mouse to
# draw. SPACE picks a new random color, q/Esc quits. Needs a terminal with
# mouse support (mouse capture is enabled for the duration of the app).

require_relative "../example_helper"

S = Ratatui::Style
W = Ratatui::Widgets

app = { points: [], color: Ratatui::Color.rgb(255, 255, 255) }

view = lambda do |frame|
  frame.render_widget(
    Ratatui::Line.raw("Click & drag to draw | SPACE new color | q quit").centered,
    Ratatui::Rect.new(frame.area.x, frame.area.y, frame.area.width, 1)
  )
  app[:points].each do |x, y, color|
    next if y.zero? # keep the header row clear

    frame.render_widget(W::Fill.new("█").style(S.new.fg(color)), Ratatui::Rect.new(x, y, 1, 1))
  end
end

handle = lambda do |event|
  case event[:type]
  when :key
    app[:color] = Ratatui::Color.rgb(rand(256), rand(256), rand(256)) if event[:key] == " "
  when :mouse
    if %i[down drag].include?(event[:action])
      app[:points] << [event[:column], event[:row], app[:color]]
    end
  end
end

quit = ->(event) { event[:type] == :key && (event[:key] == "q" || event[:key] == :esc) }

ExampleHelper.run(
  view: view, handle: handle, quit: quit,
  setup: -> { Ratatui::Events.enable_mouse },
  teardown: -> { Ratatui::Events.disable_mouse }
)
