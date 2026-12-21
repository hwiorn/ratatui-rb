# frozen_string_literal: true

# Port of the ratatui "counter-app" tutorial — the same counter, structured the
# way that chapter teaches (separate update / render steps and a saturating u8
# counter). j or Right increments, k or Left decrements, Esc/q/Ctrl-C quit.

require_relative "../example_helper"

S = Ratatui::Style
W = Ratatui::Widgets

state = { counter: 0 }

view = lambda do |frame|
  frame.render_widget(
    W::Paragraph.new(
      "\n        Press `Esc`, `Ctrl-C` or `q` to stop running.\n" \
      "        Press `j` and `k` to increment and decrement the counter respectively.\n" \
      "        Counter: #{state[:counter]}\n      "
    ).centered.style(S.new.fg(:yellow))
     .block(W::Block.bordered.title("Counter App").title_alignment(:center).border_type(:rounded)),
    frame.area
  )
end

handle = lambda do |event|
  next unless event[:type] == :key

  case event[:key]
  when :right, "j" then state[:counter] = [state[:counter] + 1, 255].min
  when :left, "k" then state[:counter] = [state[:counter] - 1, 0].max
  end
end

quit = lambda do |event|
  next false unless event[:type] == :key

  event[:key] == :esc || event[:key] == "q" ||
    (event[:key] == "c" && event[:modifiers].include?(:control))
end

ExampleHelper.run(view: view, handle: handle, quit: quit)
