# frozen_string_literal: true

require "spec_helper"

RSpec.describe "test terminal scoped snapshots" do
  let(:terminal) { Ratatui::Terminal.test(12, 3) }

  after { terminal.close }

  it "matches complete snapshots and keeps earlier results independent" do
    span = Ratatui::Span.styled("한글⭐", Ratatui::Style.new.fg(:red))
    terminal.draw { |frame| frame.render_full(span) }
    buffer = terminal.buffer
    cell = terminal.cell(0, 0)
    row = terminal.line(0)
    expect(cell.symbol).to eq(buffer.cell(0, 0).symbol)
    expect(cell.style).to eq(buffer.cell(0, 0).style)
    expect(3.times.map { |y| terminal.line(y) }).to eq(terminal.lines)
    terminal.draw { |frame| frame.render_full("new") }
    expect(cell.symbol).to eq("한")
    expect(row).to eq(buffer.lines.first)
    expect(terminal.line(0).strip).to eq("new")
  end

  it "returns nil beyond the screen and distinguishes empty rows" do
    expect(terminal.cell(12, 0)).to be_nil
    expect(terminal.cell(0, 3)).to be_nil
    expect(terminal.line(3)).to be_nil
    empty = Ratatui::Terminal.test(0, 1)
    expect(empty.line(0)).to eq("")
  ensure
    empty&.close
  end

  it "rejects access inside draw and after close" do
    terminal.draw do
      expect { terminal.cell(0, 0) }.to raise_error(RuntimeError, /draw block/)
      expect { terminal.line(0) }.to raise_error(RuntimeError, /draw block/)
    end
    terminal.close
    expect { terminal.cell(0, 0) }.to raise_error(RuntimeError, /closed/)
    expect { terminal.line(0) }.to raise_error(RuntimeError, /closed/)
  end
end
