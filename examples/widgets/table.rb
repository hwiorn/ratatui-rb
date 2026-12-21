# frozen_string_literal: true

# Port of ratatui-widgets/examples/table.rs — a navigable table with a header,
# footer and row/column/cell highlighting. hjkl/arrows navigate; q quits.
# (Row#bottom_margin is not bound and is omitted.)

require_relative "../example_helper"

S = Ratatui::Style
W = Ratatui::Widgets

state = W::TableState.new
state.select_first
state.select_first_column

view = lambda do |frame|
  top, main = Ratatui::Layout.vertical(
    [Ratatui::Constraint.length(1), Ratatui::Constraint.fill(1)]
  ).spacing(1).split(frame.area)

  title = Ratatui::Line.new([
    Ratatui::Span.styled("Table Widget", S.new.add_modifier(:bold)),
    Ratatui::Span.raw(" (Press 'q' to quit and arrow keys to navigate)"),
  ]).centered
  frame.render_widget(title, top)

  header = W::Row.new(["Ingredient", "Quantity", "Macros"]).style(S.new.add_modifier(:bold))
  rows = [
    W::Row.new(["Eggplant", "1 medium", "25 kcal, 6g carbs, 1g protein"]),
    W::Row.new(["Tomato", "2 large", "44 kcal, 10g carbs, 2g protein"]),
    W::Row.new(["Zucchini", "1 medium", "33 kcal, 7g carbs, 2g protein"]),
    W::Row.new(["Bell Pepper", "1 medium", "24 kcal, 6g carbs, 1g protein"]),
    W::Row.new(["Garlic", "2 cloves", "9 kcal, 2g carbs, 0.4g protein"]),
  ]
  footer = W::Row.new(["Ratatouille Recipe", "", "135 kcal, 31g carbs, 6.4g protein"])
                 .style(S.new.add_modifier(:italic))
  widths = [
    Ratatui::Constraint.percentage(30),
    Ratatui::Constraint.percentage(20),
    Ratatui::Constraint.percentage(50),
  ]
  table = W::Table.new(rows, widths)
                  .header(header)
                  .footer(footer)
                  .column_spacing(1)
                  .style(S.new.fg(:white))
                  .row_highlight_style(S.new.bg(:black).add_modifier(:bold))
                  .column_highlight_style(S.new.fg(:gray))
                  .cell_highlight_style(S.new.fg(:yellow).add_modifier(:reversed))
                  .highlight_symbol("🍴 ")
  frame.render_stateful_widget(table, main, state)
end

handle = lambda do |event|
  next unless event[:type] == :key

  case event[:key]
  when "j", :down then state.select_next
  when "k", :up then state.select_previous
  when "l", :right then state.select_next_column
  when "h", :left then state.select_previous_column
  when "g" then state.select_first
  when "G" then state.select_last
  end
end

quit = ->(event) { event[:type] == :key && (event[:key] == "q" || event[:key] == :esc) }

ExampleHelper.run(view: view, handle: handle, quit: quit)
