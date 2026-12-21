# frozen_string_literal: true

# Port of the ratatui "async counter" tutorial — a counter whose value can be
# changed immediately or after a simulated network request.
#   j / k        increment / decrement now
#   J / K        increment / decrement after a 1s background request
#   q            quit
# The original uses tokio tasks + an action channel; here a Ruby Thread sleeps
# and pushes the deferred action onto a Queue that the tick loop drains.

require_relative "../example_helper"

S = Ratatui::Style
W = Ratatui::Widgets

state = { counter: 0, queue: Queue.new }

view = lambda do |frame|
  frame.render_widget(
    W::Paragraph.new(
      "Press j or k to increment or decrement.\n\nCounter: #{state[:counter]}"
    ).centered.style(S.new.fg(:cyan))
     .block(W::Block.bordered.title("ratatui async counter app").title_alignment(:center).border_type(:rounded)),
    frame.area
  )
end

def network_then(state, delta)
  Thread.new do
    sleep(1)
    state[:queue] << delta
  end
end

handle = lambda do |event|
  next unless event[:type] == :key

  case event[:key]
  when "j" then state[:counter] += 1
  when "k" then state[:counter] -= 1
  when "J" then network_then(state, 1)
  when "K" then network_then(state, -1)
  end
end

tick = lambda do
  state[:counter] += state[:queue].pop until state[:queue].empty?
end

ExampleHelper.run(view: view, handle: handle, tick: tick)
