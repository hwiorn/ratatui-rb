# frozen_string_literal: true

require "spec_helper"
require_relative "support/pty"

RSpec.describe "Ratatui::Events terminal reports", skip: (Gem.win_platform? && "needs a Unix PTY") do
  # Typed last. A report that swallows input swallows this too.
  let(:end_key) { "!" }

  # The events read before `end_key`, with :stalled if it never arrives.
  def events_of(*parts)
    parts[-1] += end_key
    pty_eval(<<~RUBY, input: parts)
      terminal = Ratatui::Terminal.new
      terminal.enable_bracketed_paste
      $stdout.write(#{PtyHelpers::READY.inspect})
      $stdout.flush
      events = []
      loop do
        # Longer than the parts of an input take to arrive.
        break events << :stalled unless Ratatui::Events.poll(8000)

        event = Ratatui::Events.read
        break if event[:key] == #{end_key.inspect}

        events << event
      end
      terminal.close
      events
    RUBY
  end

  def key(name, *modifiers)
    { type: :key, key: name, modifiers: modifiers, kind: :press }
  end

  def scheme(name)
    { type: :color_scheme_changed, scheme: name }
  end

  def paste(text)
    { type: :paste, text: text }
  end

  def mouse(action)
    { type: :mouse, action: action, button: :left, column: 4, row: 2, modifiers: [] }
  end

  describe "the colour scheme report" do
    it "is an event that says dark" do
      expect(events_of("\e[?997;1n")).to eq([scheme(:dark)])
    end

    it "is an event that says light" do
      expect(events_of("\e[?997;2n")).to eq([scheme(:light)])
    end

    it "leaves the keys around it as they are" do
      expect(events_of("a\e[?997;1nbuc")).to eq([key("a"), scheme(:dark), key("b"), key("u"), key("c")])
    end

    it "leaves Ctrl+C and Ctrl+D as they are" do
      expect(events_of("\e[?997;1n\x03\x04")).to eq([scheme(:dark), key("c", :ctrl), key("d", :ctrl)])
    end

    it "is read when it arrives in pieces" do
      expect(events_of("\e[", "?99", "7;1", "na")).to eq([scheme(:dark), key("a")])
    end

    it "is read between pastes, and stays text inside one" do
      input = "\e[?997;1n\e[200~\e[?997;1n\e[201~\e[?997;2n"
      expect(events_of(input)).to eq([scheme(:dark), paste("\e[?997;1n"), scheme(:light)])
    end

    it "is read between mouse events" do
      input = "\e[?997;1n\e[<0;5;3M\e[?997;2n\e[<0;5;3m"
      expect(events_of(input)).to eq([scheme(:dark), mouse(:down), scheme(:light), mouse(:up)])
    end

    it "is read between other answers of the terminal" do
      input = "\e[?62;22c\e[?997;1n\e[?1u\e[12;40Ra"
      expect(events_of(input)).to eq([scheme(:dark), key("a")])
    end
  end

  describe "a private sequence without an event" do
    [
      "\e[?2026;2$y", # a mode report (DECRPM)
      "\e[?1;2R", # an extended cursor position report
      "\e[?997;3n", # a colour scheme that is neither dark nor light
      "\e[?0n",
      "\e[?u", # keyboard flags without flags
      "\e[>1;95;0c", # secondary device attributes
      "\e[>4;2m" # the modifyOtherKeys setting
    ].each do |sequence|
      it "is dropped at its final byte: #{sequence.inspect}" do
        expect(events_of("x#{sequence}ab")).to eq([key("x"), key("a"), key("b")])
      end
    end

    it "is dropped when it arrives in pieces" do
      expect(events_of("\e[>1;", "95;", "0ca")).to eq([key("a")])
    end
  end

  # An unsolicited device response must not be mistaken for typed commands.
  describe "an OSC, DCS or APC answer" do
    {
      "OSC ended by BEL" => "\e]10;rgb:1e1e/1e1e/2e2e\a",
      "OSC ended by ST" => "\e]10;rgb:1e1e/1e1e/2e2e\e\\",
      "DCS" => "\eP>|term 1.0\e\\",
      "APC" => "\e_Gi=1;OK\e\\"
    }.each do |kind, answer|
      it "discards the response and swallows no key after it: #{kind}" do
        expect(events_of("#{answer}ab\x03")).to eq([key("a"), key("b"), key("c", :ctrl)])
      end
    end
  end

  describe "a cut-off report" do
    {
      "Ctrl+C" => ["\e[?997;1\x03", ["c", :ctrl]],
      "Ctrl+D" => ["\e[>1;95\x04", ["d", :ctrl]],
      "Enter" => ["\e[?99\r", [:enter]],
      "Backspace" => ["\e[?99\x7F", [:backspace]],
      "an arrow key" => ["\e[?99\e[A", [:up]],
      "a letter outside ASCII" => ["\e[?99é", ["é"]]
    }.each do |name, (input, (code, *modifiers))|
      it "ends at #{name}, which is read as that key" do
        expect(events_of("#{input}a")).to eq([key(code, *modifiers), key("a")])
      end
    end
  end

describe "an OSC 11 background colour reply" do
  it "delivers { type: :background_color, r:, g:, b: } for BEL and ST without leaking keys" do
    expect(events_of("\e]11;rgb:fdfd/f6f6/e3e3\aa")).to eq([
      { type: :background_color, r: 253, g: 246, b: 227 },
      key("a")
    ])
    expect(events_of("\e]11;rgb:1e1e/1e1e/2e2e\e\\b")).to eq([
      { type: :background_color, r: 30, g: 30, b: 46 },
      key("b")
    ])
  end
end

end
