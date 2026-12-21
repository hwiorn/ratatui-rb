# frozen_string_literal: true

# Port of the ratatui "demo" app — a three-tab dashboard.
#   Tab0: gauges, sparkline, line gauge, task/log lists, bar chart, sin chart, text
#   Tab1: a servers table + a world-map canvas
#   Tab2: a colors table
# Left/Right switch tabs, Up/Down move the task list, 't' toggles the chart, q quits.
# (Unbound bits use faithful substitutes: custom sparkline/line-gauge symbols are
# omitted; the map's printed "X" markers are drawn as Points.)

require_relative "../example_helper"

C = Ratatui::Constraint
S = Ratatui::Style
W = Ratatui::Widgets

TASKS = (1..24).map { |i| "Item#{i}" }.freeze
LOG_LEVELS = %w[INFO INFO CRITICAL ERROR INFO INFO WARNING INFO INFO INFO CRITICAL INFO INFO
                INFO INFO INFO ERROR ERROR INFO INFO WARNING INFO INFO WARNING].freeze
EVENTS = (1..24).map { |i| ["B#{i}", [9, 12, 5, 8, 2, 4, 5, 9, 14, 15, 1, 0, 4, 6, 4, 6, 4, 7, 13, 8, 11, 9, 3, 5][i - 1]] }.freeze
SERVERS = [
  ["NorthAmerica-1", "New York City", 40.71, -74.00, "Up"],
  ["Europe-1", "Paris", 48.85, 2.35, "Failure"],
  ["SouthAmerica-1", "Sao Paulo", -23.54, -46.62, "Up"],
  ["Asia-1", "Singapore", 1.35, 103.86, "Up"],
].freeze
COLORS = %i[reset black red green yellow blue magenta cyan gray dark_gray
            light_red light_green light_yellow light_blue light_magenta light_cyan white].freeze

def sin_points(count, interval, period, scale, start = 0.0)
  x = start
  Array.new(count) do
    p = [x, Math.sin(x / period) * scale]
    x += interval
    p
  end
end

def new_app
  {
    tab: 0, show_chart: true, progress: 0.0,
    sparkline: Array.new(300) { rand(0..99) },
    sin1: { points: sin_points(100, 0.2, 3.0, 18.0), x: 20.0, rate: 5 },
    sin2: { points: sin_points(200, 0.1, 2.0, 10.0), x: 20.0, rate: 10 },
    window: [0.0, 20.0],
    tasks: W::ListState.new.tap { |s| s.select(0) },
    logs: LOG_LEVELS.each_with_index.map { |lvl, i| ["Event#{i + 1}", lvl] },
    barchart: EVENTS.dup,
  }
end

app = new_app

def tick!(app)
  app[:progress] = app[:progress] + 0.01
  app[:progress] = 0.0 if app[:progress] > 1.0
  app[:sparkline].shift
  app[:sparkline].push(rand(0..99))
  [app[:sin1], app[:sin2]].each do |sig|
    sig[:rate].times do
      sig[:points].shift
      x = sig[:x]
      period = sig.equal?(app[:sin1]) ? 3.0 : 2.0
      scale = sig.equal?(app[:sin1]) ? 18.0 : 10.0
      interval = sig.equal?(app[:sin1]) ? 0.2 : 0.1
      sig[:points].push([x, Math.sin(x / period) * scale])
      sig[:x] = x + interval
    end
  end
  app[:window][0] += 1.0
  app[:window][1] += 1.0
  app[:logs].unshift(app[:logs].pop)
  app[:barchart].unshift(app[:barchart].pop)
end

def draw_gauges(frame, app, area)
  frame.render_widget(W::Block.bordered.title("Graphs"), area)
  rows = Ratatui::Layout.vertical([C.length(2), C.length(3), C.length(2)]).margin(1).split(area)
  frame.render_widget(
    W::Gauge.new.gauge_style(S.new.fg(:magenta).bg(:black).add_modifier(%i[italic bold]))
            .use_unicode(true).label(format("%.1f%%", app[:progress] * 100)).ratio(app[:progress]),
    rows[0]
  )
  frame.render_widget(
    W::Sparkline.new.style(S.new.fg(:green)).data(app[:sparkline]).max(100), rows[1]
  )
  frame.render_widget(
    W::LineGauge.new.filled_style(S.new.fg(:magenta)).ratio(app[:progress]), rows[2]
  )
end

def draw_charts(frame, app, area)
  cols = app[:show_chart] ? [C.percentage(50), C.percentage(50)] : [C.percentage(100)]
  chunks = Ratatui::Layout.horizontal(cols).split(area)

  left = Ratatui::Layout.vertical(Array.new(2) { C.percentage(50) }).split(chunks[0])
  lists = Ratatui::Layout.horizontal(Array.new(2) { C.percentage(50) }).split(left[0])

  tasks = W::List.new(TASKS.map { |t| W::ListItem.new(t) })
                 .block(W::Block.bordered.title("List"))
                 .highlight_style(S.new.add_modifier(:bold)).highlight_symbol("> ")
  frame.render_stateful_widget(tasks, lists[0], app[:tasks])

  log_color = { "ERROR" => :magenta, "CRITICAL" => :red, "WARNING" => :yellow, "INFO" => :blue }
  logs = app[:logs].map do |evt, lvl|
    W::ListItem.new(Ratatui::Line.new([
      Ratatui::Span.styled(lvl.ljust(9), S.new.fg(log_color[lvl])),
      Ratatui::Span.raw(evt),
    ]))
  end
  frame.render_widget(W::List.new(logs).block(W::Block.bordered.title("List")), lists[1])

  bars = app[:barchart].map do |label, value|
    W::Bar.new(value).label(label)
          .style(S.new.fg(:green)).value_style(S.new.fg(:black).bg(:green).add_modifier(:italic))
  end
  frame.render_widget(
    W::BarChart.new([]).data(W::BarGroup.new(bars)).bar_width(3).bar_gap(2)
                .label_style(S.new.fg(:yellow)),
    left[1]
  )

  return unless app[:show_chart]

  w = app[:window]
  datasets = [
    W::Dataset.new.name("data2").marker(:dot).style(S.new.fg(:cyan)).data(app[:sin1][:points]),
    W::Dataset.new.name("data3").marker(:braille).style(S.new.fg(:yellow)).data(app[:sin2][:points]),
  ]
  chart = W::Chart.new(datasets)
                  .block(W::Block.bordered.title("Chart"))
                  .x_axis(W::Axis.new.title("X Axis").style(S.new.fg(:gray)).bounds(w[0], w[1])
                            .labels([w[0].to_i.to_s, ((w[0] + w[1]) / 2).to_i.to_s, w[1].to_i.to_s]))
                  .y_axis(W::Axis.new.title("Y Axis").style(S.new.fg(:gray)).bounds(-20.0, 20.0)
                            .labels(%w[-20 0 20]))
  frame.render_widget(chart, chunks[1])
end

def draw_text(frame, area)
  text = Ratatui::Text.new([
    Ratatui::Line.raw("This is a paragraph with several lines. Style your text the way you want."),
    Ratatui::Line.raw(""),
    Ratatui::Line.new([
      Ratatui::Span.raw("For example: "),
      Ratatui::Span.styled("under", S.new.fg(:red)), Ratatui::Span.raw(" "),
      Ratatui::Span.styled("the", S.new.fg(:green)), Ratatui::Span.raw(" "),
      Ratatui::Span.styled("rainbow", S.new.fg(:blue)), Ratatui::Span.raw("."),
    ]),
    Ratatui::Line.new([
      Ratatui::Span.raw("You can "),
      Ratatui::Span.styled("automatically", S.new.add_modifier(:bold)), Ratatui::Span.raw(" "),
      Ratatui::Span.styled("wrap", S.new.add_modifier(:reversed)), Ratatui::Span.raw(" your "),
      Ratatui::Span.styled("text", S.new.add_modifier(:underlined)), Ratatui::Span.raw("."),
    ]),
    Ratatui::Line.raw("It should display unicode characters: 10€"),
  ])
  frame.render_widget(
    W::Paragraph.new(text).block(W::Block.bordered.title("Footer")).wrap(true), area
  )
end

def draw_tab0(frame, app, area)
  rows = Ratatui::Layout.vertical([C.length(9), C.min(8), C.length(7)]).split(area)
  draw_gauges(frame, app, rows[0])
  draw_charts(frame, app, rows[1])
  draw_text(frame, rows[2])
end

def draw_tab1(frame, app, area)
  chunks = Ratatui::Layout.horizontal([C.percentage(30), C.percentage(70)]).split(area)
  rows = SERVERS.map do |name, loc, _lat, _lon, status|
    style = status == "Up" ? S.new.fg(:green) : S.new.fg(:red).add_modifier(%i[rapid_blink crossed_out])
    W::Row.new([name, loc, status]).style(style)
  end
  table = W::Table.new(rows, [C.length(15), C.length(15), C.length(10)])
                  .header(W::Row.new(%w[Server Location Status]).style(S.new.fg(:yellow)))
                  .block(W::Block.bordered.title("Servers"))
  frame.render_widget(table, chunks[0])

  shapes = [W::Shape.map(:high, :white),
            W::Shape.rectangle(0.0, 30.0, 10.0, 10.0, :yellow)]
  SERVERS.each_with_index do |s1, i|
    SERVERS[(i + 1)..].each do |s2|
      shapes << W::Shape.line(s1[3], s1[2], s2[3], s2[2], :yellow)
    end
  end
  SERVERS.each do |_n, _l, lat, lon, status|
    shapes << W::Shape.points([[lon, lat]], status == "Up" ? :green : :red)
  end
  map = W::Canvas.new.block(W::Block.bordered.title("World")).marker(:braille)
                 .x_bounds(-180.0, 180.0).y_bounds(-90.0, 90.0).shapes(shapes)
  frame.render_widget(map, chunks[1])
end

def draw_tab2(frame, _app, area)
  chunks = Ratatui::Layout.horizontal(Array.new(2) { C.ratio(1, 2) }).split(area)
  rows = COLORS.map do |c|
    W::Row.new([
      Ratatui::Span.raw("#{c}: "),
      Ratatui::Span.styled("Foreground", S.new.fg(c)),
      Ratatui::Span.styled("Background", S.new.bg(c)),
    ])
  end
  table = W::Table.new(rows, Array.new(3) { C.ratio(1, 3) }).block(W::Block.bordered.title("Colors"))
  frame.render_widget(table, chunks[0])
end

view = lambda do |frame|
  top, body = Ratatui::Layout.vertical([C.length(3), C.min(0)]).split(frame.area)
  tabs = W::Tabs.new(%w[Tab0 Tab1 Tab2])
                .block(W::Block.bordered.title("Ratatui Demo"))
                .highlight_style(S.new.fg(:yellow)).select(app[:tab]).style(S.new.fg(:green))
  frame.render_widget(tabs, top)
  case app[:tab]
  when 0 then draw_tab0(frame, app, body)
  when 1 then draw_tab1(frame, app, body)
  when 2 then draw_tab2(frame, app, body)
  end
end

handle = lambda do |event|
  next unless event[:type] == :key

  case event[:key]
  when "t" then app[:show_chart] = !app[:show_chart]
  when :up then app[:tasks].select_previous
  when :down then app[:tasks].select_next
  when :right, :tab then app[:tab] = (app[:tab] + 1) % 3
  when :left, :back_tab then app[:tab] = (app[:tab] + 2) % 3
  end
end

ExampleHelper.run(view: view, handle: handle, tick: -> { tick!(app) })
