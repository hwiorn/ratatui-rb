# frozen_string_literal: true

require "spec_helper"
require_relative "support/pty"

# REQ-RTUI-2: modes a Terminal turned on are turned off again, exactly once, and
# nothing else changes. Runs the real extension in a PTY.
RSpec.describe "Ratatui::Terminal input modes", skip: (Gem.win_platform? && "needs a Unix PTY") do
  let(:enter) { "\e[?1049h" }
  let(:leave) { "\e[?1049l" }
  let(:paste_on) { "\e[?2004h" }
  let(:paste_off) { "\e[?2004l" }
  let(:query) { "\e[?u\e[c" }
  # Flags 3: disambiguate escape codes (1) and report event types (2).
  let(:keyboard_on) { "\e[>3u" }
  let(:keyboard_off) { "\e[<1u" }
  let(:enable_both) do
    "t = Ratatui::Terminal.new; t.enable_bracketed_paste; t.enable_keyboard_enhancement"
  end

  def expect_both_reverted(out)
    [paste_on, paste_off, keyboard_on, keyboard_off].each do |sequence|
      expect(out.scan(sequence).size).to eq(1), "#{sequence.inspect} in #{out.inspect}"
    end
    # The keyboard flag stack belongs to the alternate screen, so it is popped there.
    expect(out.index(paste_off)).to be < out.index(leave)
    expect(out.index(keyboard_off)).to be < out.index(leave)
  end

  it "turns bracketed paste off on close and changes nothing else" do
    out = pty_run("t = Ratatui::Terminal.new; t.enable_bracketed_paste; t.close")
    expect(out).to eq(enter + paste_on + paste_off + leave)
  end

  it "pops the keyboard flags on close, before leaving the alternate screen" do
    out = pty_run("t = Ratatui::Terminal.new; print t.enable_keyboard_enhancement; t.close")
    expect(out).to eq(enter + query + keyboard_on + "true" + keyboard_off + leave)
  end

  it "turns each mode on once when enabled twice" do
    out = pty_run(<<~RUBY)
      t = Ratatui::Terminal.new
      2.times { t.enable_bracketed_paste }
      print Array.new(2) { t.enable_keyboard_enhancement }.inspect
      t.close
    RUBY
    expect(out.scan(query).size).to eq(1)
    expect(out).to include("[true, true]")
    expect_both_reverted(out)
  end

  it "reverts both modes once when close is called twice" do
    expect_both_reverted(pty_run("#{enable_both}; t.close; t.close"))
  end

  it "reverts both modes once when an exception in a draw block ends the program" do
    out = pty_run(%(#{enable_both}; t.draw { raise "boom" }), status: 1)
    expect(out).to include("boom")
    expect_both_reverted(out)
  end

  it "reverts both modes once when an ensure closes after an exception" do
    out = pty_run(%(#{enable_both}; begin; raise "boom"; ensure; t.close; end), status: 1)
    expect_both_reverted(out)
  end

  it "reverts both modes once when a terminal that was never closed is dropped" do
    expect_both_reverted(pty_run(enable_both))
  end

  it "writes a mode off once when it is disabled before close" do
    out = pty_run(<<~RUBY)
      #{enable_both}
      2.times { t.disable_bracketed_paste; t.disable_keyboard_enhancement }
      t.close
    RUBY
    expect_both_reverted(out)
  end

  it "leaves the output of 0.3.0 unchanged when no mode is enabled" do
    out = pty_run("t = Ratatui::Terminal.new; t.disable_bracketed_paste; t.disable_keyboard_enhancement; t.close")
    expect(out).to eq(enter + leave)
    expect(pty_run("Ratatui::Terminal.new")).to eq(enter + leave)
  end

  it "returns false and pushes nothing on a terminal without keyboard enhancement" do
    out = pty_run("t = Ratatui::Terminal.new; print t.enable_keyboard_enhancement; t.close",
                  keyboard: :unsupported)
    expect(out).to eq(enter + query + "false" + leave)
  end

  it "returns false instead of hanging on a terminal that never answers the query" do
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    out = pty_run("t = Ratatui::Terminal.new; print t.enable_keyboard_enhancement; t.close",
                  keyboard: :silent)
    expect(Process.clock_gettime(Process::CLOCK_MONOTONIC) - started).to be < 10
    expect(out).to eq(enter + query + "false" + leave)
  end

  it "writes nothing for a test terminal, which has no keyboard enhancement" do
    out = pty_run(<<~RUBY)
      t = Ratatui::Terminal.test(8, 2)
      t.enable_bracketed_paste
      print t.enable_keyboard_enhancement
      t.disable_bracketed_paste
      t.disable_keyboard_enhancement
      t.close
    RUBY
    expect(out).to eq("false")
  end

  # /dev/full fails every write, so turning the mode off and leaving the alternate
  # screen both fail; raw mode (echo off) still has to be undone.
  it "raises when a mode cannot be turned off, after restoring what it can",
     skip: (!File.exist?("/dev/full") && "needs /dev/full") do
    out = pty_run(<<~RUBY)
      require "io/console"
      t = Ratatui::Terminal.new
      t.enable_bracketed_paste
      tty = $stdout.dup
      $stdout.reopen("/dev/full", "w")
      failure = begin
        t.close
        "none"
      rescue RuntimeError => e
        e.message
      end
      state = [$stdin.echo?, t.closed?]
      $stdout.reopen(tty)
      t.close
      print failure, "|", state.inspect, "|", t.closed?
    RUBY
    expect(out).to include("No space left on device", "|[true, false]|true", paste_off, leave)
  end

  # A silent terminal, and one that stops half-way through its reply.
  { "a silent terminal" => "", "a terminal that stops half-way through its reply" => "\e[" }.each do |name, reply|
    it "ends the keyboard query within about 2 s on #{name}, with threads running" do
      result, seconds, ticks = pty_eval(<<~RUBY, keyboard: :silent, input: reply)
        terminal = Ratatui::Terminal.new
        ticks = 0
        Thread.new { loop { sleep 0.05; ticks += 1 } }
        $stdout.write(#{PtyHelpers::READY.inspect})
        $stdout.flush
        sleep 0.1
        before = ticks
        started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
        result = terminal.enable_keyboard_enhancement
        seconds = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
        during = ticks - before
        terminal.close
        [result, seconds, during]
      RUBY
      expect(result).to be(false)
      expect(seconds).to be < 2.5
      expect(ticks).to be >= 20
    end
  end

  # /dev/full fails every write, so restoring on drop fails and so does the report.
  it "exits cleanly when a dropped terminal cannot report its failed restore",
     skip: (!File.exist?("/dev/full") && "needs /dev/full") do
    pty_run(<<~RUBY)
      t = Ratatui::Terminal.new
      t.enable_bracketed_paste
      $stdout.reopen("/dev/full", "w")
      $stderr.reopen("/dev/full", "w")
    RUBY
  end

  it "refuses to change modes on a closed terminal" do
    terminal = Ratatui::Terminal.test(8, 2)
    terminal.close
    %i[enable_bracketed_paste disable_bracketed_paste
       enable_keyboard_enhancement disable_keyboard_enhancement].each do |method|
      expect { terminal.public_send(method) }.to raise_error(RuntimeError, "Terminal is closed")
    end
  end
end
