# frozen_string_literal: true
require "spec_helper"

RSpec.describe "TextPrompt" do
  def key(value, kind: :press, modifiers: [])
    { type: :key, key: value, kind: kind, modifiers: modifiers }
  end

  it "edits at the cursor and supports paste" do
    prompt = Ratatui::Widgets::TextPrompt.new("Name: ", value: "ac")
    prompt.handle(key(:left))
    prompt.handle(key("b"))
    expect(prompt.value).to eq("abc")
    prompt.handle(type: :paste, text: "xy")
    expect(prompt.value).to eq("abxyc")
    expect(prompt.cursor).to eq(4)
  end

  it "handles deletion and cursor bounds" do
    prompt = Ratatui::Widgets::TextPrompt.new("", value: "abc")
    prompt.handle(key(:home))
    prompt.handle(key(:left))
    expect(prompt.cursor).to eq(0)
    prompt.handle(key(:delete))
    expect(prompt.value).to eq("bc")
    prompt.handle(key(:end))
    prompt.handle(key(:backspace))
    expect(prompt.value).to eq("b")
  end

  it "treats combining text as one cursor unit" do
    prompt = Ratatui::Widgets::TextPrompt.new("", value: "e\u0301界")
    expect(prompt.cursor).to eq(2)
    prompt.handle(key(:left))
    prompt.handle(key(:backspace))
    expect(prompt.value).to eq("界")
  end

  it "ignores release and unsupported events" do
    prompt = Ratatui::Widgets::TextPrompt.new("")
    expect(prompt.handle(key("a", kind: :release))).to be(false)
    expect(prompt.handle(key("x", modifiers: [:control]))).to be(false)
    expect(prompt.handle(type: :resize)).to be(false)
    expect(prompt.value).to eq("")
  end

  it "submits and locks until reset" do
    prompt = Ratatui::Widgets::TextPrompt.new("", value: "a")
    expect(prompt.handle(key(:enter))).to be(true)
    expect(prompt.status).to eq(:submitted)
    expect(prompt.handle(key("b"))).to be(false)
    prompt.reset
    expect(prompt.status).to eq(:active)
    expect(prompt.value).to eq("a")
  end

  it "cancels on escape" do
    prompt = Ratatui::Widgets::TextPrompt.new("")
    prompt.handle(key(:esc))
    expect(prompt.status).to eq(:cancelled)
  end

  it "renders only within a nonzero-origin viewport" do
    target = Ratatui::Buffer.filled(Ratatui::Rect.new(0, 0, 8, 3), Ratatui::Cell.new("#"))
    prompt = Ratatui::Widgets::TextPrompt.new("N:", value: "abcdef")
    prompt.render(target, Ratatui::Rect.new(2, 1, 3, 1))
    expect(target.lines).to eq(["########", "##N:a###", "########"])
    prompt.render(target, Ratatui::Rect.new(0, 0, 0, 1))
    expect(target.cell(0, 0).symbol).to eq("#")
  end

  it "renders through a real frame" do
    terminal = Ratatui::Terminal.test(6, 1)
    terminal.draw { |f| Ratatui::Widgets::TextPrompt.new("N:", value: "abc").render(f, f.area) }
    expect(terminal.line(0)).to eq("N:abc ")
  end
  it "normalizes pasted newlines to keep the prompt single-line" do
    prompt = Ratatui::Widgets::TextPrompt.new("")
    prompt.handle(type: :paste, text: "a\r\nb\nc")
    expect(prompt.value).to eq("a b c")
  end

  it "does not expose mutable internal text" do
    prompt = Ratatui::Widgets::TextPrompt.new("", value: "abc")
    prompt.value.clear
    expect(prompt.value).to eq("abc")
  end

  it "preserves the border outside a clipped CJK value" do
    target = Ratatui::Buffer.filled(Ratatui::Rect.new(0, 0, 6, 2), Ratatui::Cell.new("#"))
    prompt = Ratatui::Widgets::TextPrompt.new("", value: "界界")
    prompt.render(target, Ratatui::Rect.new(1, 0, 3, 1))
    expect(target.cell(4, 0).symbol).to eq("#")
    expect(target.cell(0, 0).symbol).to eq("#")
    expect(target.cell(1, 1).symbol).to eq("#")
  end
  it "resegments graphemes across insertion boundaries" do
    accent = [0x301].pack("U")
    prompts = [Ratatui::Widgets::TextPrompt.new("", value: "e" + accent)]
    keyed = Ratatui::Widgets::TextPrompt.new("", value: "e")
    keyed.handle(key(accent))
    pasted = Ratatui::Widgets::TextPrompt.new("", value: "e")
    pasted.handle(type: :paste, text: accent)
    prompts.concat([keyed, pasted])
    prompts.each do |prompt|
      expect(prompt.cursor).to eq(1)
      prompt.handle(key(:backspace))
      expect(prompt.value).to eq("")
    end
  end

  it "normalizes initial newlines before reset snapshots" do
    prompt = Ratatui::Widgets::TextPrompt.new("", value: "a\r\nb\nc")
    expect(prompt.value).to eq("a b c")
    prompt.handle(key("x"))
    prompt.reset
    expect(prompt.value).to eq("a b c")
  end
end
