# frozen_string_literal: true

require "spec_helper"
require_relative "support/pty"

# REQ-RTUI-1, REQ-RTUI-3: a paste arrives as one event carrying its text, and
# modified Enter keys stay distinct. REQ-RTUI-4: waiting for input leaves other
# threads running. Runs the real extension in a PTY.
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

    it "delivers 1 MB of text within one second", :native_speed do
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
    # Clearing asks where the cursor is, which makes crossterm open its reader.
    it "reads keys when the terminal was cleared before the first poll" do
      events = pty_eval(<<~RUBY, input: "a")
        terminal = Ratatui::Terminal.new
        terminal.clear
        quiet = Ratatui::Events.poll(0)
        $stdout.write(#{PtyHelpers::READY.inspect})
        $stdout.flush
        key = Ratatui::Events.read if Ratatui::Events.poll(5000)
        terminal.clear
        after = Ratatui::Events.poll(50)
        terminal.close
        [quiet, key && key[:key], after]
      RUBY
      expect(events).to eq([false, "a", false])
    end

    let(:burst) { ("a".."z").cycle.first(3000).join }
    let(:ready) { "$stdout.write(#{PtyHelpers::READY.inspect}); $stdout.flush" }

    it "delivers every key of a burst longer than one read without further input" do
      expect(pty_events(burst).map { |event| event.fetch(:key) }.join).to eq(burst)
    end

    def polled_at_once
      pty_eval(<<~RUBY, input: "x")
        terminal = Ratatui::Terminal.new
        Ratatui::Events.poll(1)
        polls = Array.new(21) do
          started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
          [Ratatui::Events.poll(0), Process.clock_gettime(Process::CLOCK_MONOTONIC) - started]
        end
        idle = polls.any?(&:first)
        seconds = polls.map(&:last).sort[10]
        #{ready}
        IO.select([$stdin], nil, nil, 5)
        waiting = Ratatui::Events.poll(0)
        event = Ratatui::Events.read if waiting
        terminal.close
        [idle, seconds, waiting, event]
      RUBY
    end

    it "answers poll(0) at once, true only while input is waiting" do
      idle, _, waiting, event = polled_at_once
      expect([idle, waiting, event]).to eq([false, true, key_event("x")])
    end

    it "answers poll(0) within 20 ms", :native_speed do
      _, seconds = polled_at_once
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

    # The rest of each sequence is typed two PtyHelpers::PAUSE after its start, so
    # a slow machine stays far below the bound and a blocked poll far above it.
    [
      ["the start of a paste", ["\e[200~abc", "", "def\e[201~"], { type: :paste, text: "abcdef" }],
      ["the start of an escape sequence", ["\e[", "", "13;2u"],
       { type: :key, key: :enter, modifiers: [:shift], kind: :press }]
    ].each do |name, parts, whole|
      it "returns from poll while only #{name} has arrived" do
        early, seconds, event = pty_eval(<<~RUBY, input: parts)
          terminal = Ratatui::Terminal.new
          terminal.enable_bracketed_paste
          #{ready}
          IO.select([$stdin], nil, nil, 5)
          started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
          early = Ratatui::Events.poll(100)
          seconds = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
          event = Ratatui::Events.read if Ratatui::Events.poll(5000)
          terminal.close
          [early, seconds, event]
        RUBY
        expect(event).to eq(whole)
        expect(seconds).to be < 1.0
        expect(early).to be(false)
      end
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

  describe "waiting for input with other threads" do
    let(:ready) { "$stdout.write(#{PtyHelpers::READY.inspect}); $stdout.flush" }
    # A 10 ms thread, and `rate`, which counts its ticks a second while a block
    # runs. How soon it wakes is up to the timers of the machine (about 30 ms on
    # CI's macOS), so a wait is compared with a plain sleep in the same process.
    let(:ticker) do
      "ticks = 0; Thread.new { loop { sleep 0.01; ticks += 1 } }; sleep 0.02; " \
        "rate = ->(&work) { from, before = #{clock}, ticks; work.call; (ticks - before) / (#{clock} - from) }"
    end
    let(:clock) { "Process.clock_gettime(Process::CLOCK_MONOTONIC)" }
    # "x" is typed PtyHelpers::PAUSE seconds after the script is ready, so a wait
    # that cannot be interrupted still ends.
    let(:later_key) { ["", "x"] }

    def waited_for_nothing
      polls = pty_eval(<<~RUBY)
        terminal = Ratatui::Terminal.new
        polls = Array.new(3) do
          started = #{clock}
          [Ratatui::Events.poll(200), #{clock} - started]
        end
        terminal.close
        polls
      RUBY
      arrived, seconds = polls.transpose
      [arrived, seconds]
    end

    it "returns false after the full 200 ms when nothing arrives" do
      arrived, seconds = waited_for_nothing
      expect(arrived).to all(be(false))
      expect(seconds).to all(be >= 0.2)
    end

    it "returns soon after the 200 ms when nothing arrives", :native_speed do
      _, seconds = waited_for_nothing
      expect(seconds.min).to be < 0.35
    end

    it "lets a 10 ms thread run during poll(200) as it does during a sleep", :native_speed do
      alone, during = pty_eval(<<~RUBY)
        terminal = Ratatui::Terminal.new
        #{ticker}
        alone = rate.call { sleep 0.2 }
        during = rate.call { Ratatui::Events.poll(200) }
        terminal.close
        [alone, during]
      RUBY
      expect_ticks(alone, during)
    end

    def waited_for_a_key
      pty_eval(<<~RUBY, input: later_key)
        terminal = Ratatui::Terminal.new
        #{ticker}
        alone = rate.call { sleep #{PtyHelpers::PAUSE} }
        #{ready}
        arrived = nil
        during = rate.call { arrived = Ratatui::Events.poll(5000) }
        event = Ratatui::Events.read if arrived
        terminal.close
        [arrived, alone, during, event]
      RUBY
    end

    it "returns an event that arrives during the wait, with other threads running" do
      arrived, _, _, event = waited_for_a_key
      expect([arrived, event]).to eq([true, key_event("x")])
    end

    it "lets other threads run at their rate while a waiting poll is answered", :native_speed do
      _, alone, during = waited_for_a_key
      expect_ticks(alone, during)
    end

    def read_while_others_tick
      pty_eval(<<~RUBY, input: later_key)
        terminal = Ratatui::Terminal.new
        #{ticker}
        alone = rate.call { sleep #{PtyHelpers::PAUSE} }
        #{ready}
        event = nil
        during = rate.call { event = Ratatui::Events.read }
        terminal.close
        [alone, during, event]
      RUBY
    end

    it "lets other threads run while read blocks" do
      _, _, event = read_while_others_tick
      expect(event).to eq(key_event("x"))
    end

    it "lets other threads run at their rate while read blocks", :native_speed do
      alone, during = read_while_others_tick
      expect_ticks(alone, during)
    end

    # At least half the ticks of a sleep: a wait that keeps the interpreter lock
    # leaves the thread next to none.
    def expect_ticks(alone, during)
      expect(alone).to be > 0
      expect(during).to be >= alone / 2, "ticks a second: #{during} waiting, #{alone} sleeping"
    end

    # Raises in a thread blocked in `wait`, then reads the key typed afterwards.
    def interrupted(wait)
      pty_eval(<<~RUBY, input: later_key)
        terminal = Ratatui::Terminal.new
        #{ready}
        started = #{clock}
        waiter = Thread.new do
          Ratatui::Events.#{wait}
          "not interrupted"
        rescue RuntimeError => e
          e.message
        end
        sleep 0.1
        waiter.raise("stop")
        stopped = waiter.value
        seconds = #{clock} - started
        event = Ratatui::Events.read if Ratatui::Events.poll(5000)
        terminal.close
        [stopped, seconds, event]
      RUBY
    end

    it "stops a waiting poll on Thread#raise and keeps reading afterwards" do
      stopped, _, event = interrupted("poll(3000)")
      expect([stopped, event]).to eq(["stop", key_event("x")])
    end

    it "stops a waiting poll on Thread#raise within 0.8 s", :native_speed do
      _, seconds = interrupted("poll(3000)")
      expect(seconds).to be < 0.8
    end

    it "stops a waiting read on Thread#raise and keeps reading afterwards" do
      stopped, _, event = interrupted("read")
      expect([stopped, event]).to eq(["stop", key_event("x")])
    end

    it "stops a waiting read on Thread#raise within 0.8 s", :native_speed do
      _, seconds = interrupted("read")
      expect(seconds).to be < 0.8
    end

    def killed_and_signalled
      pty_eval(<<~RUBY, input: later_key)
        terminal = Ratatui::Terminal.new
        #{ready}
        started = #{clock}
        waiter = Thread.new { Ratatui::Events.read }
        sleep 0.1
        waiter.kill
        killed = waiter.join(5) ? waiter.value : "still waiting"
        trap("USR1") { raise "signal" }
        sender = Thread.new do
          sleep 0.1
          Process.kill("USR1", Process.pid)
        end
        trapped = begin
          Ratatui::Events.poll(3000)
          "not interrupted"
        rescue RuntimeError => e
          e.message
        end
        sender.join
        seconds = #{clock} - started
        terminal.close
        [killed, trapped, seconds]
      RUBY
    end

    it "ends a waiting read on Thread#kill and a waiting poll on a signal whose trap raises" do
      killed, trapped = killed_and_signalled
      expect([killed, trapped]).to eq([nil, "signal"])
    end

    it "ends a waiting read on Thread#kill and a waiting poll on a signal within 0.8 s", :native_speed do
      _, _, seconds = killed_and_signalled
      expect(seconds).to be < 0.8
    end

    # The rest of the paste is typed two PtyHelpers::PAUSE after its start, so a
    # slow machine stays far below the bounds and a blocked wait far above them.
    let(:split_paste) { ["\e[200~abc", "", "def\e[201~"] }

    def raised_half_way
      pty_eval(<<~RUBY, input: split_paste)
        terminal = Ratatui::Terminal.new
        terminal.enable_bracketed_paste
        #{ready}
        IO.select([$stdin], nil, nil, 5)
        waiter = Thread.new do
          Ratatui::Events.poll(3000)
          "not interrupted"
        rescue RuntimeError => e
          e.message
        end
        sleep 0.2
        started = #{clock}
        waiter.raise("stop")
        stopped = waiter.value
        seconds = #{clock} - started
        event = Ratatui::Events.read if Ratatui::Events.poll(5000)
        terminal.close
        [stopped, seconds, event]
      RUBY
    end

    it "stops a poll on Thread#raise while a paste is half received, keeping its start" do
      stopped, _, event = raised_half_way
      expect([stopped, event]).to eq(["stop", paste_event("abcdef")])
    end

    it "stops a poll on Thread#raise while a paste is half received within 1 s", :native_speed do
      _, seconds = raised_half_way
      expect(seconds).to be < 1.0
    end

    def timed_out_half_way
      pty_eval(<<~RUBY, input: split_paste)
        require "timeout"
        terminal = Ratatui::Terminal.new
        terminal.enable_bracketed_paste
        #{ready}
        IO.select([$stdin], nil, nil, 5)
        started = #{clock}
        raised = begin
          Timeout.timeout(0.3) { Ratatui::Events.read }
          false
        rescue Timeout::Error
          true
        end
        seconds = #{clock} - started
        event = Ratatui::Events.read
        terminal.close
        [raised, seconds, event]
      RUBY
    end

    it "lets Timeout.timeout end a read while a paste is half received" do
      raised, seconds, event = timed_out_half_way
      expect([raised, event]).to eq([true, paste_event("abcdef")])
      expect(seconds).to be >= 0.3
    end

    it "lets Timeout.timeout end a read while a paste is half received within 1 s", :native_speed do
      _, seconds = timed_out_half_way
      expect(seconds).to be < 1.0
    end

    def drained_half_way
      pty_eval(<<~RUBY, input: split_paste)
        terminal = Ratatui::Terminal.new
        terminal.enable_bracketed_paste
        #{ready}
        events = []
        longest = 0.0
        wakeups = 0
        while events.empty? && wakeups < 10 && IO.select([$stdin], nil, nil, 3)
          wakeups += 1
          started = #{clock}
          events << Ratatui::Events.read while Ratatui::Events.poll(0)
          longest = [longest, #{clock} - started].max
        end
        terminal.close
        [events, longest, wakeups]
      RUBY
    end

    it "drains through IO.select without hanging while a paste is half received" do
      events, _, wakeups = drained_half_way
      expect(events).to eq([paste_event("abcdef")])
      expect(wakeups).to be < 10
    end

    it "holds no drain through IO.select for a second while a paste is half received", :native_speed do
      _, longest = drained_half_way
      expect(longest).to be < 1.0
    end

    it "waits without spinning the CPU, idle or half-way through a paste", :native_speed do
      idle, half = pty_eval(<<~RUBY, input: ["\e[200~abc", "", "def\e[201~"])
        terminal = Ratatui::Terminal.new
        terminal.enable_bracketed_paste
        cpu = -> { Process.clock_gettime(Process::CLOCK_PROCESS_CPUTIME_ID) }
        before = cpu.call
        Ratatui::Events.poll(1000)
        idle = cpu.call - before
        #{ready}
        IO.select([$stdin], nil, nil, 5)
        before = cpu.call
        Ratatui::Events.poll(1000)
        half = cpu.call - before
        terminal.close
        [idle, half]
      RUBY
      expect(idle).to be < 0.1
      expect(half).to be < 0.1
    end

    it "shares keys between two waiting readers without losing or repeating any" do
      typed = ("a".."p").cycle.first(1000).join
      seen = pty_eval(<<~RUBY, input: ["", "#{typed}qq"])
        terminal = Ratatui::Terminal.new
        readers = Array.new(2) do
          Thread.new do
            keys = []
            while (key = Ratatui::Events.read.fetch(:key)) != "q"
              keys << key
            end
            keys
          end
        end
        done = false
        poller = Thread.new { Ratatui::Events.poll(1) until done }
        #{ready}
        seen = readers.map(&:value)
        done = true
        poller.join
        terminal.close
        seen
      RUBY
      expect(seen.flatten.tally).to eq(typed.chars.tally)
    end

    it "stays interruptible when raw mode is turned on during a wait" do
      ended = pty_eval(<<~RUBY, input: "\e[")
        require "io/console"
        require "timeout"
        $stdin.noecho do
          ended = nil
          reader = Thread.new do
            Timeout.timeout(1.5) { Ratatui::Events.read }
          rescue Timeout::Error
            ended = :timed_out
          end
          #{ready}
          sleep 0.5
          terminal = Ratatui::Terminal.new
          reader.join(5)
          terminal.close
          ended
        end
      RUBY
      expect(ended).to eq(:timed_out)
    end

    def timed_out_on_a_cooked_terminal
      pty_eval(<<~RUBY, input: "\e[200~abc\n")
        require "timeout"
        #{ready}
        started = #{clock}
        begin
          Timeout.timeout(1) { Ratatui::Events.read }
        rescue Timeout::Error
          #{clock} - started
        end
      RUBY
    end

    it "times out half-way through a paste on a cooked terminal too" do
      seconds = timed_out_on_a_cooked_terminal
      expect(seconds).to be_a(Float)
    end

    it "times out half-way through a paste on a cooked terminal within 1.5 s", :native_speed do
      seconds = timed_out_on_a_cooked_terminal
      expect(seconds).to be < 1.5
    end

    def waited_after_a_short_one
      pty_eval(<<~RUBY, input: split_paste)
        terminal = Ratatui::Terminal.new
        terminal.enable_bracketed_paste
        long = Thread.new do
          started = #{clock}
          Ratatui::Events.poll(600)
          #{clock} - started
        end
        short = Thread.new { Ratatui::Events.poll(100) }
        #{ready}
        short.join
        seconds = long.value
        event = Ratatui::Events.read
        terminal.close
        [seconds, event]
      RUBY
    end

    it "keeps a long wait bounded after a short one ends during a half-received paste" do
      _, event = waited_after_a_short_one
      expect(event).to eq(paste_event("abcdef"))
    end

    it "ends a long wait within 1.5 s after a short one ends during a half-received paste", :native_speed do
      seconds, = waited_after_a_short_one
      expect(seconds).to be < 1.5
    end

    def waited_with_interrupts_masked
      pty_eval(<<~RUBY)
        terminal = Ratatui::Terminal.new
        arrived = nil
        waiter = Thread.new do
          Thread.handle_interrupt(RuntimeError => :never) { arrived = Ratatui::Events.poll(600) }
          "not interrupted"
        rescue RuntimeError => e
          e.message
        end
        sleep 0.1
        before = Process.clock_gettime(Process::CLOCK_PROCESS_CPUTIME_ID)
        waiter.raise("stop")
        stopped = waiter.value
        cpu = Process.clock_gettime(Process::CLOCK_PROCESS_CPUTIME_ID) - before
        terminal.close
        [stopped, arrived, cpu]
      RUBY
    end

    it "finishes a wait whose interrupts are masked, without spinning" do
      stopped, arrived = waited_with_interrupts_masked
      expect([stopped, arrived]).to eq(["stop", false])
    end

    it "uses under 0.1 s of processor time for a wait whose interrupts are masked", :native_speed do
      _, _, cpu = waited_with_interrupts_masked
      expect(cpu).to be < 0.1
    end

    it "answers poll in a child forked during a wait and leaves its terminal as it was" do
      parent_event, child = pty_eval(<<~RUBY, input: later_key)
        require "timeout"
        terminal = Ratatui::Terminal.new
        reader = Thread.new { Ratatui::Events.read }
        sleep 0.2
        from_child, to_parent = IO.pipe
        pid = fork do
          sleep 1.5
          before = `stty -g`
          started = #{clock}
          arrived = Ratatui::Events.poll(100)
          prompt = #{clock} - started < 1.5
          ended = begin
            Timeout.timeout(0.3) { Ratatui::Events.read }
            false
          rescue Timeout::Error
            true
          end
          to_parent.write(Marshal.dump([arrived, prompt, ended, `stty -g` == before]))
          to_parent.close
          exit!
        end
        to_parent.close
        #{ready}
        child = Marshal.load(from_child.read)
        Process.wait(pid)
        parent_event = reader.value
        terminal.close
        [parent_event, child]
      RUBY
      expect(parent_event).to eq(key_event("x"))
      expect(child).to eq([false, true, true, true])
    end
  end

  # Without the extended key protocol Esc is the single byte ESC, and each input
  # here is written at once, as keys are that waited while the program was busy.
  describe "Esc keys that wait together" do
    it "reports two waiting Esc presses as two Esc keys" do
      expect(pty_events("\e\e")).to eq([key_event(:esc)] * 2)
    end

    it "reports three waiting Esc presses as three Esc keys" do
      expect(pty_events("\e\e\e")).to eq([key_event(:esc)] * 3)
    end

    it "reports Esc before Alt and a letter as Esc and that key with Alt" do
      expect(pty_events("\e\ea")).to eq([key_event(:esc), key_event("a", :alt)])
    end

    { up: "\e[A", down: "\e[B", right: "\e[C", left: "\e[D" }.each do |arrow, sequence|
      it "reports Esc before the #{arrow} arrow as Esc and the arrow" do
        expect(pty_events("\e#{sequence}")).to eq([key_event(:esc), key_event(arrow)])
      end
    end

    it "reports Esc before an arrow in application cursor form as Esc and the arrow" do
      expect(pty_events("\e\eOA")).to eq([key_event(:esc), key_event(:up)])
    end

    # A terminal sends these very bytes for Alt and the key, so they stay Alt.
    { "a letter" => "a", "a slash" => "/" }.each do |name, char|
      it "reports ESC and #{name} as that key with Alt" do
        expect(pty_events("\e#{char}")).to eq([key_event(char, :alt)])
      end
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
