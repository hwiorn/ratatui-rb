# frozen_string_literal: true
require "spec_helper"

RSpec.describe "Menu and Dialog" do
  def key(value)
    { type: :key, key: value, kind: :press, modifiers: [] }
  end

  it "activates a menu item through Router" do
    chosen = []
    menu = Ratatui::Interact::Menu.new(%w[Open Quit]) { |item| chosen << item }
    router = Ratatui::Interact::Router.new
    router.focus.register(menu)
    router.handle(key(:down))
    router.handle(key(:enter))
    expect(chosen).to eq(["Quit"])
  end

  it "records a dialog choice and ignores further input" do
    dialog = Ratatui::Interact::Dialog.new("Save?", choices: %w[Yes No])
    dialog.handle_key(key(:right))
    dialog.handle_key(key(:enter))
    expect(dialog.result).to eq("No")
    expect(dialog.status).to eq(:submitted)
    expect(dialog.handle_key(key(:left))).to be(false)
  end

  it "cancels a dialog" do
    dialog = Ratatui::Interact::Dialog.new("Save?", choices: %w[Yes No])
    dialog.handle_key(key(:esc))
    expect(dialog.status).to eq(:cancelled)
    expect(dialog.result).to be_nil
  end

  it "rejects a dialog without choices" do
    expect { Ratatui::Interact::Dialog.new("Save?", choices: []) }.to raise_error(ArgumentError)
  end

  it "draws message and choices within its viewport" do
    dialog = Ratatui::Interact::Dialog.new("Save?", choices: %w[Yes No])
    terminal = Ratatui::Terminal.test(16, 3)
    terminal.draw { |frame| dialog.render(frame, frame.area) }
    expect(terminal.line(0)).to include("Save?")
    expect(terminal.line(1)).to include("[Yes]")
  end
end
