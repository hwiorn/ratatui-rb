# frozen_string_literal: true

# Port of ratatui examples/apps/canvas — a world map, a bouncing-ball "pong"
# canvas and a boxes canvas. hjkl move the view marker reference, Enter cycles
# the marker, q quits. (The mouse-drawing panel needs mouse capture, which is
# not bound, so it is replaced by an extra boxes panel.)

require_relative "../example_helper"

S = Ratatui::Style
W = Ratatui::Widgets

MARKERS = %i[dot braille block half_block bar].freeze
app = {
  ball: { x: 20.0, y: 40.0, vx: 1.0, vy: 1.0, radius: 10.0 },
  playground: { left: 10.0, right: 210.0, top: 10.0, bottom: 110.0 },
  marker: 0,
}

def map_canvas(marker)
  W::Canvas.new.x_bounds(-180.0, 180.0).y_bounds(-90.0, 90.0).marker(marker)
           .block(W::Block.bordered.title("World"))
           .shapes([W::Shape.map(:high, :green), W::Shape.points([[2.3, 48.9], [-74.0, 40.7]], :yellow)])
end

def pong_canvas(marker, ball)
  W::Canvas.new.x_bounds(10.0, 210.0).y_bounds(10.0, 110.0).marker(marker)
           .block(W::Block.bordered.title("Pong"))
           .shapes([W::Shape.circle(ball[:x], ball[:y], ball[:radius], :yellow)])
end

def boxes_canvas(marker)
  W::Canvas.new.x_bounds(0.0, 100.0).y_bounds(0.0, 100.0).marker(marker)
           .block(W::Block.bordered.title("Boxes"))
           .shapes([
             W::Shape.rectangle(10.0, 10.0, 30.0, 30.0, :red),
             W::Shape.rectangle(50.0, 40.0, 40.0, 50.0, :blue),
             W::Shape.line(0.0, 0.0, 100.0, 100.0, :white),
           ])
end

view = lambda do |frame|
  marker = MARKERS[app[:marker]]
  text_area, down = Ratatui::Layout.vertical(
    [Ratatui::Constraint.length(1), Ratatui::Constraint.fill(1)]
  ).split(frame.area)
  frame.render_widget(
    Ratatui::Line.raw("<q> Quit | <enter> Change Marker (#{marker})").centered, text_area
  )
  map, right = Ratatui::Layout.horizontal(Array.new(2) { Ratatui::Constraint.fill(1) }).split(down)
  pong, boxes = Ratatui::Layout.vertical(Array.new(2) { Ratatui::Constraint.fill(1) }).split(right)
  frame.render_widget(map_canvas(marker), map)
  frame.render_widget(pong_canvas(marker, app[:ball]), pong)
  frame.render_widget(boxes_canvas(marker), boxes)
end

handle = lambda do |event|
  app[:marker] = (app[:marker] + 1) % MARKERS.length if event[:type] == :key && event[:key] == :enter
end

tick = lambda do
  b = app[:ball]
  pg = app[:playground]
  b[:vx] = -b[:vx] if b[:x] - b[:radius] < pg[:left] || b[:x] + b[:radius] > pg[:right]
  b[:vy] = -b[:vy] if b[:y] - b[:radius] < pg[:top] || b[:y] + b[:radius] > pg[:bottom]
  b[:x] += b[:vx]
  b[:y] += b[:vy]
end

ExampleHelper.run(view: view, handle: handle, tick: tick)
