# frozen_string_literal: true

# Port of ratatui examples/apps/table — an interactive table with a scrollbar
# and a cycling color palette. ↑↓ move rows, ←→ move columns, Shift+←→ cycle
# colors, Esc/q quits. (Tailwind palettes approximated with named colors.)

require_relative "../example_helper"

S = Ratatui::Style
W = Ratatui::Widgets

PALETTES = %i[blue green magenta red].freeze
HEADER = %w[Name Address Email].freeze
DATA = [
  ["Leilani Kong", "12 Mountain View, Springfield", "leilani@example.com"],
  ["Cohen Bates", "98 Ocean Drive, Rivertown", "cohen@example.com"],
  ["Hester Frame", "3 Maple Street, Lakeside", "hester@example.com"],
  ["Macey Pollard", "47 Sunset Blvd, Hilltop", "macey@example.com"],
  ["Wilfred Mott", "1 Powell Estate, London", "wilfred@example.com"],
  ["Donna Noble", "5 Chiswick Lane, London", "donna@example.com"],
  ["Rose Tyler", "48 Bucknall House, London", "rose@example.com"],
  ["Martha Jones", "9 Royal Hope, London", "martha@example.com"],
  ["Amy Pond", "Leadworth Cottage, Gloucester", "amy@example.com"],
  ["Clara Oswald", "Coal Hill School, London", "clara@example.com"],
].freeze

app = { color: 0, state: W::TableState.new, scroll: W::ScrollbarState.new(DATA.length * 4) }
app[:state].select(0)

view = lambda do |frame|
  palette = PALETTES[app[:color]]
  main, footer = Ratatui::Layout.vertical(
    [Ratatui::Constraint.fill(1), Ratatui::Constraint.length(3)]
  ).split(frame.area)

  header = W::Row.new(HEADER).style(S.new.fg(:white).bg(palette).add_modifier(:bold))
  rows = DATA.each_with_index.map do |cells, i|
    bg = i.even? ? Ratatui::Color.indexed(235) : Ratatui::Color.indexed(236)
    W::Row.new(cells).style(S.new.fg(:gray).bg(bg)).height(1)
  end
  widths = [
    Ratatui::Constraint.percentage(25),
    Ratatui::Constraint.percentage(45),
    Ratatui::Constraint.percentage(30),
  ]
  table = W::Table.new(rows, widths)
                  .header(header)
                  .block(W::Block.bordered.border_type(:double).border_style(S.new.fg(palette)))
                  .row_highlight_style(S.new.fg(palette).add_modifier(:reversed))
                  .column_highlight_style(S.new.fg(palette))
                  .cell_highlight_style(S.new.fg(palette).add_modifier(:bold))
                  .highlight_symbol(" > ")
                  .highlight_spacing(:always)
  frame.render_stateful_widget(table, main, app[:state])

  frame.render_stateful_widget(
    W::Scrollbar.new(:vertical_right), main.inner(Ratatui::Margin.new(0, 1)), app[:scroll]
  )

  frame.render_widget(
    W::Paragraph.new("(Esc) quit | (up/down) row | (left/right) column | (Shift+left/right) color")
                .alignment(:center)
                .block(W::Block.bordered.border_style(S.new.fg(palette))),
    footer
  )
end

handle = lambda do |event|
  next unless event[:type] == :key

  shift = event[:modifiers].include?(:shift)
  case event[:key]
  when :down then app[:state].select_next
  when :up then app[:state].select_previous
  when :right then shift ? (app[:color] = (app[:color] + 1) % PALETTES.length) : app[:state].select_next_column
  when :left then shift ? (app[:color] = (app[:color] + PALETTES.length - 1) % PALETTES.length) : app[:state].select_previous_column
  end
  app[:scroll].position((app[:state].selected || 0) * 4)
end

quit = ->(event) { event[:type] == :key && (event[:key] == "q" || event[:key] == :esc) }

ExampleHelper.run(view: view, handle: handle, quit: quit)
