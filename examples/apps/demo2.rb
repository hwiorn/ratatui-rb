# frozen_string_literal: true

# Port of the ratatui "demo2" app — a themed, five-tab showcase:
#   About (mascot + description), Recipe (steps + ingredients table),
#   Email (inbox list + message), Traceroute (hops + ping + world map),
#   Weather (calendar + bar charts + gauges).
# h/l (or Left/Right/Tab) switch tabs, j/k move the row, q quits.
# (The RgbSwatch gradient background is approximated by a solid theme color and
# the "destroy" effect is omitted.)

require "date"
require_relative "../example_helper"

C = Ratatui::Constraint
S = Ratatui::Style
W = Ratatui::Widgets

DARK_BLUE = Ratatui::Color.rgb(16, 24, 48)
WHITE = Ratatui::Color.rgb(238, 238, 238)
LIGHT_GRAY = Ratatui::Color.rgb(188, 188, 188)
MID_GRAY = Ratatui::Color.rgb(128, 128, 128)
LIGHT_YELLOW = Ratatui::Color.rgb(192, 192, 96)
LIGHT_GREEN = Ratatui::Color.rgb(64, 192, 96)

TABS = %w[About Recipe Email Traceroute Weather].freeze

INGREDIENTS = [
  ["1", "Aubergine"], ["1", "Courgette"], ["2", "Tomato"], ["1", "Onion"],
  ["2", "Garlic"], ["1", "Bell Pepper"], ["3tbsp", "Olive Oil"], ["1tsp", "Thyme"]
].freeze
RECIPE = [
  ["1. ", "Preheat the oven to 180°C."],
  ["2. ", "Slice the vegetables thinly."],
  ["3. ", "Layer them in a baking dish."],
  ["4. ", "Drizzle with olive oil and herbs."],
  ["5. ", "Bake for 45 minutes."],
].freeze
EMAILS = [
  ["Alice", "Lunch?", "Want to grab lunch today?"],
  ["Bob", "Re: PR review", "Looks good, merging now."],
  ["Carol", "Release notes", "Draft attached for review."],
].freeze
HOPS = [
  ["gateway", "192.168.1.1", [40.71, -74.0]],
  ["isp-core", "10.0.0.1", [48.85, 2.35]],
  ["backbone", "172.16.0.1", [1.35, 103.86]],
  ["dest", "93.184.216.34", [-23.54, -46.62]],
].freeze
TEMPS = [12, 15, 14, 18, 20, 22, 19, 16, 14, 13].freeze

state = { tab: 0, about_row: 0, recipe_row: 0, email_idx: 0, trace_row: 0 }

def render_title_bar(frame, app, area)
  title, tabs = Ratatui::Layout.horizontal([C.min(0), C.length(43)]).split(area)
  frame.render_widget(Ratatui::Span.styled("Ratatui", S.new.fg(WHITE).bg(DARK_BLUE).add_modifier(:bold)), title)
  frame.render_widget(
    W::Tabs.new(TABS).select(app[:tab])
           .style(S.new.fg(MID_GRAY).bg(DARK_BLUE))
           .highlight_style(S.new.fg(WHITE).add_modifier(%i[bold reversed]))
           .divider(""),
    tabs
  )
end

def render_bottom_bar(frame, area)
  hints = [["H/L", "Tab"], ["K/J", "Row"], ["Q", "Quit"]]
  spans = hints.flat_map do |key, desc|
    [Ratatui::Span.styled(" #{key} ", S.new.fg(Ratatui::Color.rgb(8, 8, 8)).bg(Ratatui::Color.rgb(68, 68, 68))),
     Ratatui::Span.styled(" #{desc} ", S.new.fg(Ratatui::Color.rgb(68, 68, 68)).bg(Ratatui::Color.rgb(8, 8, 8)))]
  end
  frame.render_widget(Ratatui::Line.new(spans), area)
end

def about_tab(frame, app, area)
  logo_area, desc = Ratatui::Layout.horizontal([C.length(34), C.min(0)]).split(area)
  eye = app[:about_row].even? ? :default : :red
  frame.render_widget(W::Mascot.new.set_eye(eye), logo_area.inner(Ratatui::Margin.new(2, 0)))
  frame.render_widget(
    W::Paragraph.new("- cooking up terminal user interfaces -\n\nRatatui is a Rust crate that " \
                     "provides widgets and draws them to the screen efficiently every frame.")
                .style(S.new.fg(LIGHT_GRAY).bg(DARK_BLUE))
                .block(W::Block.new.borders(:top).title("Ratatui").title_alignment(:center))
                .wrap(true),
    desc.inner(Ratatui::Margin.new(2, 4))
  )
end

def recipe_tab(frame, app, area)
  recipe, ingredients = Ratatui::Layout.horizontal([C.length(44), C.min(0)]).split(area)
  app[:recipe_steps] ||= begin
    lines = RECIPE.map do |step, text|
      Ratatui::Line.new([Ratatui::Span.styled(step, S.new.fg(WHITE).add_modifier(:bold)),
                         Ratatui::Span.styled(text, S.new.fg(:gray))])
    end
    W::Paragraph.new(Ratatui::Text.new(lines)).wrap(true)
  end
  frame.render_widget(app[:recipe_steps], recipe)

  app[:ingredients] ||= W::Table.new(INGREDIENTS, [C.length(7), C.length(30)])
                                .header(W::Row.new(%w[Qty Ingredient]).style(S.new.fg(LIGHT_YELLOW).add_modifier(:bold)))
                                .row_highlight_style(S.new.add_modifier(:reversed))
                                .block(W::Block.bordered.title("Ingredients"))
  selection = app[:ingredient_state] ||= W::TableState.new
  selection.select(app[:recipe_row])
  frame.render_stateful_widget(app[:ingredients], ingredients, selection)
end

def email_tab(frame, app, area)
  inbox, body = Ratatui::Layout.vertical([C.length(6), C.min(0)]).split(area)
  items = EMAILS.each_with_index.map do |(from, subject, _), _i|
    W::ListItem.new(Ratatui::Line.new([
      Ratatui::Span.styled(from.ljust(8), S.new.fg(LIGHT_GREEN)),
      Ratatui::Span.raw(subject),
    ]))
  end
  st = W::ListState.new
  st.select(app[:email_idx])
  frame.render_stateful_widget(
    W::List.new(items).block(W::Block.bordered.title("Inbox")).highlight_symbol("> ")
            .highlight_style(S.new.add_modifier(:bold)),
    inbox, st
  )
  from, subject, text = EMAILS[app[:email_idx]]
  headers = Ratatui::Text.new([
    Ratatui::Line.new([Ratatui::Span.styled("From: ", S.new.add_modifier(:bold)), Ratatui::Span.raw(from)]),
    Ratatui::Line.new([Ratatui::Span.styled("Subject: ", S.new.add_modifier(:bold)), Ratatui::Span.raw(subject)]),
    Ratatui::Line.raw(""),
    Ratatui::Line.raw(text),
  ])
  frame.render_widget(W::Paragraph.new(headers).block(W::Block.bordered.title("Message")).wrap(true), body)
end

def traceroute_tab(frame, app, area)
  left, map_area = Ratatui::Layout.horizontal(Array.new(2) { C.ratio(1, 2) }).split(area)
  hops_area, ping = Ratatui::Layout.vertical([C.min(0), C.length(3)]).split(left)

  rows = HOPS.map { |host, addr, _| W::Row.new([host, addr]) }
  st = W::TableState.new
  st.select(app[:trace_row])
  table = W::Table.new(rows, [C.max(100), C.length(15)])
                  .header(W::Row.new(%w[Host Address]).style(S.new.fg(LIGHT_YELLOW)))
                  .row_highlight_style(S.new.add_modifier(:reversed))
                  .block(W::Block.bordered.title("Traceroute"))
  frame.render_stateful_widget(table, hops_area, st)

  frame.render_widget(
    W::Sparkline.new.data(Array.new(20) { rand(1..8) }).style(S.new.fg(LIGHT_GREEN))
                .block(W::Block.bordered.title("Ping")),
    ping
  )

  shapes = [W::Shape.map(:high, LIGHT_GRAY)]
  sel = app[:trace_row]
  if sel < HOPS.length - 1
    a = HOPS[sel][2]
    b = HOPS[sel + 1][2]
    shapes << W::Shape.line(a[1], a[0], b[1], b[0], LIGHT_YELLOW)
  end
  HOPS.each { |_h, _a, (lat, lon)| shapes << W::Shape.points([[lon, lat]], LIGHT_GREEN) }
  frame.render_widget(
    W::Canvas.new.block(W::Block.bordered.title("Map")).marker(:braille)
             .x_bounds(-180.0, 180.0).y_bounds(-90.0, 90.0).shapes(shapes),
    map_area
  )
end

def weather_tab(frame, _app, area)
  cal_area, charts = Ratatui::Layout.horizontal([C.length(23), C.min(0)]).split(area)
  now = Time.now
  frame.render_widget(
    W::Calendar.new(now.year, now.month, now.day)
               .show_month_header(S.new.add_modifier(:bold))
               .add_event(now.year, now.month, now.day, S.new.fg(:red).add_modifier(:bold)),
    cal_area
  )
  top, bottom = Ratatui::Layout.vertical(Array.new(2) { C.ratio(1, 2) }).split(charts)
  bars = TEMPS.each_with_index.map { |t, h| W::Bar.new(t).label("#{h}h") }
  frame.render_widget(
    W::BarChart.new(bars).bar_width(3).block(W::Block.bordered.title("Temps")), top
  )
  hbars = TEMPS.first(5).each_with_index.map { |t, i| W::Bar.new(t).label("D#{i}") }
  frame.render_widget(
    W::BarChart.new(hbars).direction(:horizontal).bar_width(1)
                .block(W::Block.bordered.title("Forecast")),
    bottom
  )
end

view = lambda do |frame|
  frame.render_widget(W::Fill.new(" ").style(S.new.bg(DARK_BLUE)), frame.area)
  title_bar, tab_area, bottom = Ratatui::Layout.vertical(
    [C.length(1), C.min(0), C.length(1)]
  ).split(frame.area)
  render_title_bar(frame, state, title_bar)
  case state[:tab]
  when 0 then about_tab(frame, state, tab_area)
  when 1 then recipe_tab(frame, state, tab_area)
  when 2 then email_tab(frame, state, tab_area)
  when 3 then traceroute_tab(frame, state, tab_area)
  when 4 then weather_tab(frame, state, tab_area)
  end
  render_bottom_bar(frame, bottom)
end

handle = lambda do |event|
  next unless event[:type] == :key

  rows = { 0 => :about_row, 1 => :recipe_row, 2 => :email_idx, 3 => :trace_row }
  limit = { 0 => 99, 1 => INGREDIENTS.length, 2 => EMAILS.length, 3 => HOPS.length }
  case event[:key]
  when "l", :right, :tab then state[:tab] = (state[:tab] + 1) % TABS.length
  when "h", :left then state[:tab] = (state[:tab] + TABS.length - 1) % TABS.length
  when "j", :down
    key = rows[state[:tab]]
    state[key] = (state[key] + 1) % limit[state[:tab]] if key
  when "k", :up
    key = rows[state[:tab]]
    state[key] = (state[key] + limit[state[:tab]] - 1) % limit[state[:tab]] if key
  end
end

ExampleHelper.run(view: view, handle: handle)
