# frozen_string_literal: true

# Port of ratatui-widgets/examples/shadow.rs — popups with drop shadows.
# (ratatui's `Shadow.symbol("$")` and `Shadow.custom(dimmed())` need a 'static
# &str / closure and are not bound; those quadrants use dark_shade/light_shade.)

require_relative "../example_helper"

S = Ratatui::Style
W = Ratatui::Widgets

# Center a smaller rect (percentage of width/height) inside `area`.
def centered(area, pct_w, pct_h)
  cols = Ratatui::Layout.horizontal([
    Ratatui::Constraint.percentage((100 - pct_w) / 2),
    Ratatui::Constraint.percentage(pct_w),
    Ratatui::Constraint.percentage((100 - pct_w) / 2),
  ]).split(area)
  Ratatui::Layout.vertical([
    Ratatui::Constraint.percentage((100 - pct_h) / 2),
    Ratatui::Constraint.percentage(pct_h),
    Ratatui::Constraint.percentage((100 - pct_h) / 2),
  ]).split(cols[1])[1]
end

def background(frame, area, style)
  text = (["Slice, layer, and bake the vegetables. "] * 8).join
  frame.render_widget(
    W::Paragraph.new(text).block(W::Block.bordered).wrap(true).style(style),
    area
  )
end

def popup(frame, area, block)
  rect = centered(area, 60, 60)
  frame.render_widget(W::Clear.new, rect)
  frame.render_widget(block, rect)
end

view = lambda do |frame|
  title_area, content = Ratatui::Layout.vertical(
    [Ratatui::Constraint.length(1), Ratatui::Constraint.fill(1)]
  ).spacing(1).split(frame.area)
  frame.render_widget(
    Ratatui::Line.new([Ratatui::Span.styled("Shadow Widget (press 'q' to quit)",
                                             S.new.add_modifier(:bold))]).centered,
    title_area
  )

  top, bottom = Ratatui::Layout.vertical(
    Array.new(2) { Ratatui::Constraint.percentage(50) }
  ).spacing(1).split(content)
  top_left, top_right = Ratatui::Layout.horizontal(
    Array.new(2) { Ratatui::Constraint.percentage(50) }
  ).spacing(1).split(top)
  bottom_left, bottom_right = Ratatui::Layout.horizontal(
    Array.new(2) { Ratatui::Constraint.percentage(50) }
  ).spacing(1).split(bottom)

  background(frame, top_left, S.new.fg(:white).bg(:blue))
  popup(frame, top_left,
        W::Block.bordered.title("Overlay shadow").style(S.new.fg(:black).bg(:yellow))
                .shadow(W::Shadow.overlay.style(S.new.bg(:dark_gray))))

  background(frame, top_right, S.new.fg(:white))
  popup(frame, top_right,
        W::Block.bordered.title("Block shadow").style(S.new.fg(:black).bg(:yellow))
                .shadow(W::Shadow.block.style(S.new.fg(:dark_gray)).offset(2, 1)))

  background(frame, bottom_left, S.new.fg(:white))
  popup(frame, bottom_left,
        W::Block.bordered.title("Dark shadow").style(S.new.fg(:white).bg(:red))
                .shadow(W::Shadow.dark_shade.style(S.new.fg(:dark_gray)).offset(2, 1)))

  background(frame, bottom_right, S.new.fg(:white).bg(:blue))
  popup(frame, bottom_right,
        W::Block.bordered.title("Light shadow").style(S.new.fg(:black).bg(:green))
                .shadow(W::Shadow.light_shade.style(S.new.bg(:dark_gray)).offset(2, 1)))
end

ExampleHelper.run(view: view)
