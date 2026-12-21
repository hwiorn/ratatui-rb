# frozen_string_literal: true

# Port of ratatui examples/apps/constraint-explorer — interactively build a
# horizontal layout. 1-6 change the selected constraint's type, j/k (or up/down)
# change its value, h/l move the selection, a/x add/remove a block, +/- change
# spacing, q quits.

require_relative "../example_helper"

C = Ratatui::Constraint
S = Ratatui::Style
W = Ratatui::Widgets

COLORS = {
  length: :blue, min: :green, max: :red, percentage: :cyan, ratio: :magenta, fill: :yellow
}.freeze

state = {
  constraints: [{ t: :length, v: 20 }, { t: :length, v: 20 }, { t: :length, v: 20 }],
  sel: 0, spacing: 0, value: 20
}

def to_constraint(spec)
  case spec[:t]
  when :length then C.length(spec[:v])
  when :min then C.min(spec[:v])
  when :max then C.max(spec[:v])
  when :percentage then C.percentage(spec[:v])
  when :fill then C.fill(spec[:v])
  when :ratio then C.ratio(1, [spec[:v], 1].max)
  end
end

def label(spec)
  spec[:t] == :ratio ? "Ratio(1,#{spec[:v]})" : "#{spec[:t].to_s.capitalize}(#{spec[:v]})"
end

view = lambda do |frame|
  help_area, main = Ratatui::Layout.vertical(
    [C.length(4), C.fill(1)]
  ).split(frame.area)

  frame.render_widget(
    W::Paragraph.new(Ratatui::Text.new([
      Ratatui::Line.new([Ratatui::Span.styled("Constraint Explorer (q to quit)", S.new.add_modifier(:bold))]),
      Ratatui::Line.raw("1-6 type | j/k value | h/l select | a add | x delete | +/- spacing=#{state[:spacing]}"),
      Ratatui::Line.raw("types: 1 Min 2 Max 3 Length 4 Percentage 5 Ratio 6 Fill"),
    ])),
    help_area
  )

  return if state[:constraints].empty?

  cells = Ratatui::Layout.horizontal(state[:constraints].map { |s| to_constraint(s) })
                         .spacing(state[:spacing]).split(main)
  state[:constraints].each_with_index do |spec, i|
    color = COLORS[spec[:t]]
    block = W::Block.bordered.title(label(spec)).style(S.new.bg(color).fg(:black))
    block = block.border_type(:thick).border_style(S.new.fg(:white).add_modifier(:bold)) if i == state[:sel]
    frame.render_widget(block, cells[i]) if cells[i]
  end
end

handle = lambda do |event|
  next unless event[:type] == :key

  cs = state[:constraints]
  sel = state[:sel]
  types = { "1" => :min, "2" => :max, "3" => :length, "4" => :percentage, "5" => :ratio, "6" => :fill }
  case event[:key]
  when *types.keys then cs[sel][:t] = types[event[:key]] unless cs.empty?
  when "+" then state[:spacing] += 1
  when "-" then state[:spacing] = [state[:spacing] - 1, 0].max
  when "x"
    unless cs.empty?
      cs.delete_at(sel)
      state[:sel] = [sel - 1, 0].max
    end
  when "a"
    cs.insert(sel, { t: :length, v: state[:value] })
  when "k", :up then cs[sel][:v] += 1 unless cs.empty?
  when "j", :down then cs[sel][:v] = [cs[sel][:v] - 1, 0].max unless cs.empty?
  when "h", :left then state[:sel] = (sel + cs.length - 1) % cs.length unless cs.empty?
  when "l", :right then state[:sel] = (sel + 1) % cs.length unless cs.empty?
  end
end

ExampleHelper.run(view: view, handle: handle)
