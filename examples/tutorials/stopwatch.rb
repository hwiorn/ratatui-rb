# frozen_string_literal: true

# Port of the ratatui "stopwatch" tutorial — a tick-driven stopwatch with lap
# splits and an FPS counter.
#   space        start (when stopped) or record a split (when running)
#   enter / s    stop
#   q            quit
# The original renders the elapsed time with tui-big-text; here it is a large
# centered paragraph. Monotonic time comes from Process::CLOCK_MONOTONIC.

require_relative "../example_helper"

S = Ratatui::Style
W = Ratatui::Widgets
C = Ratatui::Constraint

def now
  Process.clock_gettime(Process::CLOCK_MONOTONIC)
end

state = { mode: :stopped, splits: [], fps_start: now, frames: 0, fps: 0.0 }

def elapsed(state)
  return 0.0 if state[:splits].empty?

  if state[:mode] == :running
    now - state[:splits].first
  else
    state[:splits].last - state[:splits].first
  end
end

def record_split(state)
  state[:splits] << now if state[:mode] == :running
end

def format_duration(secs)
  format("%02d:%02d.%03d", (secs / 60).to_i, secs.to_i % 60, (secs * 1000).to_i % 1000)
end

view = lambda do |frame|
  rows = Ratatui::Layout.vertical([
    C.length(2), C.length(8), C.length(1), C.min(0), C.length(1)
  ]).split(frame.area)
  top = Ratatui::Layout.horizontal([C.length(20), C.min(0)]).split(rows[0])

  frame.render_widget(W::Paragraph.new("Stopwatch Example"), top[0])
  frame.render_widget(
    W::Paragraph.new(format("%.2f fps", state[:fps])).style(S.new.add_modifier(:dim)).right_aligned, top[1]
  )

  timer_style = state[:mode] == :running ? S.new.fg(:green) : S.new.fg(:red)
  frame.render_widget(
    W::Paragraph.new(format_duration(elapsed(state))).centered.style(timer_style)
                .block(W::Block.bordered), rows[1]
  )

  frame.render_widget(W::Paragraph.new("Splits:"), rows[2])
  lines = state[:splits].each_cons(2).each_with_index.map do |(prev, cur), i|
    Ratatui::Line.new([
      Ratatui::Span.raw(format("#%02d -- ", i + 1)),
      Ratatui::Span.styled(format_duration(cur - prev), S.new.fg(:yellow)),
      Ratatui::Span.raw(" -- "),
      Ratatui::Span.raw(format_duration(cur - state[:splits].first)),
    ])
  end.reverse
  frame.render_widget(W::Paragraph.new(Ratatui::Text.new(lines)), rows[3])

  action = state[:mode] == :stopped ? "start" : "split"
  frame.render_widget(
    W::Paragraph.new(Ratatui::Line.new([
      Ratatui::Span.raw("space "), Ratatui::Span.styled(action, S.new.add_modifier(:dim)),
      Ratatui::Span.raw(" enter "), Ratatui::Span.styled("stop", S.new.add_modifier(:dim)),
      Ratatui::Span.raw(" q "), Ratatui::Span.styled("quit", S.new.add_modifier(:dim)),
    ])).style(S.new.fg(:gray)),
    rows[4]
  )
end

handle = lambda do |event|
  next unless event[:type] == :key

  case event[:key]
  when " "
    if state[:mode] == :stopped
      state[:splits] = []
      state[:mode] = :running
      record_split(state)
    else
      record_split(state)
    end
  when :enter, "s"
    record_split(state)
    state[:mode] = :stopped
  end
end

tick = lambda do
  state[:frames] += 1
  span = now - state[:fps_start]
  if span >= 1.0
    state[:fps] = state[:frames] / span
    state[:fps_start] = now
    state[:frames] = 0
  end
end

ExampleHelper.run(view: view, handle: handle, tick: tick)
