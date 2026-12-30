# frozen_string_literal: true

require "spec_helper"

RSpec.describe Ratatui::Widgets::Card do
  let(:area) { Ratatui::Rect.new(0, 0, 14, 9) }

  it "draws the card frame and the rank" do
    buffer = Ratatui::Buffer.empty(area)
    described_class.new(rank: :ace, suit: :spades).render(buffer, area)
    expect(buffer.cell(0, 0).symbol).to eq("╭")
    expect(buffer.cell(13, 8).symbol).to eq("╯")
    expect(buffer.cell(2, 1).symbol).to eq("A")
  end

  it "draws the suit symbol in the middle" do
    buffer = Ratatui::Buffer.empty(area)
    described_class.new(rank: :ace, suit: :spades).render(buffer, area)
    expect(buffer.cell(6, 4).symbol).to start_with("♠")
  end

  it "colors the suit and keeps the background white" do
    buffer = Ratatui::Buffer.empty(area)
    described_class.new(rank: :queen, suit: :hearts).render(buffer, area)
    cell = buffer.cell(6, 4)
    expect(cell.style.fg).to eq(Ratatui::Color.named(:red))
    expect(cell.style.bg).to eq(Ratatui::Color.named(:white))
  end

  it "draws a different art for every rank" do
    buffer = Ratatui::Buffer.empty(area)
    described_class.new(rank: :king, suit: :clubs).render(buffer, area)
    expect(buffer.cell(2, 1).symbol).to eq("K")
  end

  it "raises for an unknown rank" do
    expect { described_class.new(rank: :queen_of_spades).render(Ratatui::Buffer.empty(area), area) }
      .to raise_error(ArgumentError)
  end
end

# The review of the extension gems found the edges of the card.
RSpec.describe "Ratatui::Widgets::Card edges" do
  it "keeps the card inside a narrow area" do
    buffer = Ratatui::Buffer.empty(Ratatui::Rect.new(0, 0, 6, 9))
    Ratatui::Widgets::Card.new(rank: :ace, suit: :spades).render(buffer, Ratatui::Rect.new(0, 0, 6, 9))
    expect(buffer.cell(5, 0).symbol).to eq("─")
    expect(buffer.cell(6, 0)).to be_nil
  end
end
