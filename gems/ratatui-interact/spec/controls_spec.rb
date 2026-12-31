# frozen_string_literal: true
require "spec_helper"

RSpec.describe "Interact controls" do
  def key(name, kind: :press)
    { type: :key, key: name, kind: kind, modifiers: [] }
  end

  it "activates a button through the focus router" do
    calls = 0
    button = Ratatui::Interact::Button.new("OK") { calls += 1 }
    router = Ratatui::Interact::Router.new
    router.focus.register(button)
    expect(router.handle(key(:enter))).to be(true)
    expect(router.handle(key(:enter, kind: :release))).to be(false)
    expect(calls).to eq(1)
  end

  it "does not activate a disabled button" do
    calls = 0
    button = Ratatui::Interact::Button.new("OK", disabled: true) { calls += 1 }
    expect(button.handle_key(key(" "))).to be(false)
    expect(calls).to eq(0)
  end

  it "toggles a checkbox and reports its new state" do
    states = []
    checkbox = Ratatui::Interact::Checkbox.new("Agree") { |checked| states << checked }
    checkbox.handle_key(key(" "))
    expect(checkbox.checked?).to be(true)
    checkbox.handle_key(key(" "))
    expect(states).to eq([true, false])
  end

  it "routes a mouse release to a checkbox" do
    checkbox = Ratatui::Interact::Checkbox.new("Agree")
    router = Ratatui::Interact::Router.new
    router.mouse.add(checkbox, Ratatui::Rect.new(0, 0, 10, 1))
    router.handle(type: :mouse, action: :down, button: :left, column: 1, row: 0)
    router.handle(type: :mouse, action: :up, button: :left, column: 1, row: 0)
    expect(checkbox.checked?).to be(true)
  end

  it "renders a bounded checkbox through Buffer and Frame" do
    checkbox = Ratatui::Interact::Checkbox.new("Agree", checked: true)
    target = Ratatui::Buffer.filled(Ratatui::Rect.new(0, 0, 8, 2), Ratatui::Cell.new("#"))
    checkbox.render(target, Ratatui::Rect.new(1, 0, 4, 1))
    expect(target.lines).to eq(["#[x] ###", "########"])
    terminal = Ratatui::Terminal.test(10, 1)
    terminal.draw { |frame| checkbox.render(frame, frame.area) }
    expect(terminal.line(0)).to eq("[x] Agree ")
  end
  it "ignores unpaired releases and releases after a rejected press" do
    checkbox = Ratatui::Interact::Checkbox.new("Agree")
    up = { type: :mouse, action: :up, button: :left }
    expect(checkbox.handle_mouse(up)).to be(false)
    checkbox.handle_mouse(type: :mouse, action: :down, button: :right)
    expect(checkbox.handle_mouse(up)).to be(false)
    expect(checkbox.checked?).to be(false)
    checkbox.disabled = true
    checkbox.handle_mouse(type: :mouse, action: :down, button: :left)
    checkbox.disabled = false
    expect(checkbox.handle_mouse(up)).to be(false)
  end

  it "activates once per accepted press and release" do
    count = 0
    button = Ratatui::Interact::Button.new("OK") { count += 1 }
    expect(button.handle_mouse(type: :mouse, action: :down, button: :left)).to be(true)
    expect(button.handle_mouse(type: :mouse, action: :up, button: :left)).to be(true)
    expect(button.handle_mouse(type: :mouse, action: :up, button: :left)).to be(false)
    expect(count).to eq(1)
  end

  it "cancels an armed press when disabled" do
    checkbox = Ratatui::Interact::Checkbox.new("Agree")
    checkbox.handle_mouse(type: :mouse, action: :down, button: :left)
    checkbox.disabled = true
    checkbox.disabled = false
    expect(checkbox.handle_mouse(type: :mouse, action: :up, button: :left)).to be(false)
    expect(checkbox.checked?).to be(false)
  end
end
