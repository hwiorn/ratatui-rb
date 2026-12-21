# frozen_string_literal: true

require "spec_helper"

# Exercises the whole surface composing in a single draw: layout splitting,
# styled text, several widgets (stateful and stateless), and the event API.
RSpec.describe "ratatui-rb integration" do
  it "lays out and renders a multi-widget dashboard via a test terminal" do
    terminal = Ratatui::Terminal.test(40, 12)
    list_state = Ratatui::Widgets::ListState.new
    list_state.select(1)

    terminal.draw do |frame|
      rows = Ratatui::Layout.vertical([
        Ratatui::Constraint.length(3),
        Ratatui::Constraint.min(0),
        Ratatui::Constraint.length(1),
      ]).split(frame.area)

      title = Ratatui::Widgets::Paragraph.new(
        Ratatui::Line.new([
          Ratatui::Span.styled("rata", Ratatui::Style.new.fg(:cyan).add_modifier(:bold)),
          Ratatui::Span.raw("tui-rb"),
        ])
      ).block(Ratatui::Widgets::Block.bordered.title("title"))
      frame.render_widget(title, rows[0])

      cols = Ratatui::Layout.horizontal([
        Ratatui::Constraint.percentage(50),
        Ratatui::Constraint.percentage(50),
      ]).split(rows[1])

      items = %w[alpha beta gamma].map { |s| Ratatui::Widgets::ListItem.new(s) }
      list = Ratatui::Widgets::List.new(items).highlight_symbol("> ")
      frame.render_stateful_widget(list, cols[0], list_state)

      gauge = Ratatui::Widgets::Gauge.new.ratio(0.66).label("66%")
      frame.render_widget(gauge, cols[1])

      frame.render_widget(Ratatui::Widgets::Paragraph.new("press q to quit"), rows[2])
    end

    buffer = terminal.buffer
    expect(buffer.area).to eq(Ratatui::Rect.new(0, 0, 40, 12))
    # Title border + content rendered on the top rows.
    row0 = (0...40).map { |x| buffer.cell(x, 0).symbol }.join
    expect(row0).to include("title")
    # Footer text rendered on the last row.
    last = (0...40).map { |x| buffer.cell(x, 11).symbol }.join
    expect(last).to include("press q to quit")
  end

  it "exposes the event API surface" do
    expect(Ratatui::Events).to respond_to(:poll)
    expect(Ratatui::Events).to respond_to(:read)
  end
end
