# frozen_string_literal: true

require "spec_helper"
require_relative "support/pty"

# REQ-RTUI-1, REQ-RTUI-3: a paste arrives as one event carrying its text, and
# modified Enter keys stay distinct. Runs the real extension in a PTY.
RSpec.describe "Ratatui::Events terminal input", skip: (Gem.win_platform? && "needs a Unix PTY") do
  let(:paste_start) { "\e[200~" }
  let(:paste_end) { "\e[201~" }

  def pasted(text)
    "#{paste_start}#{text}#{paste_end}"
  end

  def paste_event(text)
    { type: :paste, text: text }
  end

  def key_event(key, *modifiers, kind: :press)
    { type: :key, key: key, modifiers: modifiers, kind: kind }
  end

  def expect_paste_then(events, text, *following)
    expect(events.first.fetch(:type)).to eq(:paste)
    expect(events).to eq([paste_event(text), *following])
  end

  describe "bracketed paste" do
    it "delivers an empty paste as one event with empty text" do
      expect_paste_then(pty_events(pasted("")), "")
    end

    it "delivers Korean text and emoji unchanged" do
      text = "한글과 이모지 👩‍💻🎉 섞인 글"
      expect_paste_then(pty_events(pasted(text)), text)
    end

    it "delivers multi-line text as one event with its line breaks" do
      text = "첫 줄\n둘째 줄\r\nthird\rfourth\n"
      expect_paste_then(pty_events(pasted(text)), text)
    end

    # Compares without eq on the text so a failure does not print a megabyte.
    it "delivers 1 MB of text whole in one event" do
      line = "붙여넣은 line 0123456789\n"
      text = line * (1_048_576 / line.bytesize + 1)
      events = pty_events(pasted(text))
      expect(events.first.fetch(:type)).to eq(:paste)
      expect(events.size).to eq(1)
      expect(events.first.fetch(:text).bytesize).to eq(text.bytesize)
      expect(events.first.fetch(:text) == text).to be(true)
    end

    it "delivers 1 MB of text within one second" do
      size = 1_048_576
      elapsed, type, bytesize = pty_eval(<<~RUBY, input: pasted("a" * size))
        terminal = Ratatui::Terminal.new
        terminal.enable_bracketed_paste
        started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
        $stdout.write(#{PtyHelpers::READY.inspect})
        $stdout.flush
        event = Ratatui::Events.read if Ratatui::Events.poll(5000)
        elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
        terminal.close
        [elapsed, event&.fetch(:type), event&.fetch(:text, nil)&.bytesize]
      RUBY
      expect(type).to eq(:paste)
      expect(bytesize).to eq(size)
      expect(elapsed).to be < 1.0
    end

    it "delivers a key pressed right after a paste as its own event" do
      expect_paste_then(pty_events("#{pasted("본문")}\r"), "본문", key_event(:enter))
    end

    # The terminal is read 1024 bytes at a time: here the paste fills whole reads
    # exactly, so the key is still unread when the paste event is returned.
    it "delivers that key when the paste ends exactly on a read boundary" do
      [1, 2].each do |reads|
        text = "a" * (reads * 1024 - pasted("").bytesize)
        expect_paste_then(pty_events("#{pasted(text)}x"), text, key_event("x"))
      end
    end

    # The end marker itself is not covered: inside pasted text it cannot be told
    # apart from the end of the paste, so terminals must strip it.
    it "keeps escape sequences inside a paste as text, never as key events" do
      text = "\e[31mred\e[0m \e\e[13;2u #{paste_start} \e[201 ~ \e"
      expect_paste_then(pty_events(pasted(text)), text)
    end
  end

  describe "reading the terminal" do
    let(:burst) { ("a".."z").cycle.first(3000).join }
    let(:ready) { "$stdout.write(#{PtyHelpers::READY.inspect}); $stdout.flush" }

    it "delivers every key of a burst longer than one read without further input" do
      expect(pty_events(burst).map { |event| event.fetch(:key) }.join).to eq(burst)
    end

    it "answers poll(0) at once, true only while input is waiting" do
      idle, seconds, waiting, event = pty_eval(<<~RUBY, input: "x")
        terminal = Ratatui::Terminal.new
        Ratatui::Events.poll(1)
        started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
        idle = Ratatui::Events.poll(0)
        seconds = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
        #{ready}
        IO.select([$stdin], nil, nil, 5)
        waiting = Ratatui::Events.poll(0)
        event = Ratatui::Events.read if waiting
        terminal.close
        [idle, seconds, waiting, event]
      RUBY
      expect([idle, waiting, event]).to eq([false, true, key_event("x")])
      expect(seconds).to be < 0.02
    end

    # An event loop waits on $stdin and then drains with poll(0). Input the reader
    # leaves behind keeps $stdin readable, so the loop would spin on it.
    it "drains a burst through IO.select and poll(0) without spinning" do
      keys, wakeups = pty_eval(<<~RUBY, input: burst)
        terminal = Ratatui::Terminal.new
        #{ready}
        keys = +""
        wakeups = 0
        while wakeups < 10 && IO.select([$stdin], nil, nil, 0.5)
          wakeups += 1
          keys << Ratatui::Events.read.fetch(:key) while Ratatui::Events.poll(0)
        end
        terminal.close
        [keys, wakeups]
      RUBY
      expect(keys).to eq(burst)
      expect(wakeups).to be < 10
    end

    # The second part is typed PtyHelpers::PAUSE seconds after the first.
    it "delivers a paste that arrives in two parts as one event" do
      expect(pty_events(["\e[200~abc", "def\e[201~"])).to eq([paste_event("abcdef")])
    end

    it "delivers an escape sequence that arrives in two parts as one key" do
      expect(pty_events(["\e[", "13;2u"])).to eq([key_event(:enter, :shift)])
    end

    it "reports a window resize" do
      event = pty_eval(<<~RUBY, resize: [30, 100])
        terminal = Ratatui::Terminal.new
        Ratatui::Events.poll(1)
        #{ready}
        event = Ratatui::Events.read if Ratatui::Events.poll(5000)
        terminal.close
        event
      RUBY
      expect(event).to eq(type: :resize, width: 100, height: 30)
    end
  end

  describe "Enter and Esc with keyboard enhancement" do
    def enhanced_events(input)
      pty_events(input, keyboard: :supported)
    end

    it "reports Enter without modifiers" do
      expect(enhanced_events("\r")).to eq([key_event(:enter)])
    end

    it "reports Shift+Enter with the shift modifier" do
      expect(enhanced_events("\e[13;2u")).to eq([key_event(:enter, :shift)])
    end

    it "reports Ctrl+Enter with the ctrl modifier" do
      expect(enhanced_events("\e[13;5u")).to eq([key_event(:enter, :ctrl)])
    end

    it "reports a lone Esc as one Esc key, in plain and extended form" do
      expect(enhanced_events("\e")).to eq([key_event(:esc)])
      expect(enhanced_events("\e[27u")).to eq([key_event(:esc)])
    end

    it "reports releasing Enter and Shift+Enter with kind release" do
      expect(enhanced_events("\e[13;1:3u\e[13;2u\e[13;2:3u")).to eq(
        [key_event(:enter, kind: :release), key_event(:enter, :shift), key_event(:enter, :shift, kind: :release)]
      )
    end

    it "reports Enter from a terminal that does not send the extended form" do
      expect(pty_events("\r", keyboard: :unsupported)).to eq([key_event(:enter)])
    end
  end
end
