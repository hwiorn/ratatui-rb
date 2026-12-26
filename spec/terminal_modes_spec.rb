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

  # The answer to the keyboard query, its seconds, and ticks a second asleep and
  # during it, on a terminal that answers +reply+ and no more.
  def queried_on_a_quiet_terminal(reply)
    pty_eval(<<~RUBY, keyboard: :silent, input: reply)
      clock = -> { Process.clock_gettime(Process::CLOCK_MONOTONIC) }
      terminal = Ratatui::Terminal.new
      ticks = 0
      Thread.new { loop { sleep 0.05; ticks += 1 } }
      # Ticks a second in a plain sleep, to compare with: how soon the thread
      # wakes is up to the timers of the machine.
      from, before = clock.call, ticks
      sleep 0.5
      alone = (ticks - before) / (clock.call - from)
      $stdout.write(#{PtyHelpers::READY.inspect})
      $stdout.flush
      sleep 0.1
      before = ticks
      started = clock.call
      result = terminal.enable_keyboard_enhancement
      seconds = clock.call - started
      during = (ticks - before) / seconds
      terminal.close
      [result, seconds, alone, during]
    RUBY
  end

  # A silent terminal, and one that stops half-way through its reply.
  { "a silent terminal" => "", "a terminal that stops half-way through its reply" => "\e[" }.each do |name, reply|
    it "gives up the keyboard query on #{name}" do
      result, = queried_on_a_quiet_terminal(reply)
      expect(result).to be(false)
    end

    it "ends the keyboard query within about 2 s on #{name}, with threads running", :native_speed do
      _, seconds, alone, during = queried_on_a_quiet_terminal(reply)
      expect(seconds).to be < 2.5
      expect(alone).to be > 0
      expect(during).to be >= alone / 2, "ticks a second: #{during} waiting, #{alone} sleeping"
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

# REQ-RTUI-5: draw(synchronized: true) wraps exactly one frame in the synchronized
# output marks, and a draw without it writes what it wrote before.
RSpec.describe "Ratatui::Terminal synchronized draw", skip: (Gem.win_platform? && "needs a Unix PTY") do
  let(:sync_begin) { "\e[?2026h" }
  let(:sync_end) { "\e[?2026l" }
  let(:marks) { /\e\[\?2026[hl]/ }

  def drawing(*texts, options: "")
    draws = texts.map do |text|
      "t.draw#{options} { |f| f.render_widget(Ratatui::Widgets::Paragraph.new(#{text.inspect}), f.area) }"
    end
    "t = Ratatui::Terminal.new; #{draws.join('; ')}; t.close"
  end

  def synchronized(*texts)
    drawing(*texts, options: "(synchronized: true)")
  end

  it "writes the same bytes without the synchronized option as with it off" do
    plain = pty_run(drawing("hello"))
    expect(plain).to include("hello")
    expect(plain).not_to match(marks)
    expect(pty_run(drawing("hello", options: "(synchronized: false)"))).to eq(plain)
  end

  it "wraps a synchronized frame in one begin mark and one end mark" do
    out = pty_run(synchronized("hello"))
    expect(out.scan(/#{marks}|hello/)).to eq([sync_begin, "hello", sync_end])
  end

  it "wraps two synchronized frames in a pair of marks each" do
    out = pty_run(synchronized("first", "second"))
    expect(out.scan(/#{marks}|first|second/)).to eq(
      [sync_begin, "first", sync_end, sync_begin, "second", sync_end]
    )
  end

  it "sends the end mark when the synchronized draw block raises" do
    out = pty_run(%(t = Ratatui::Terminal.new; t.draw(synchronized: true) { raise "boom" }), status: 1)
    expect(out.scan(/#{marks}|\e\[\?1049l/)).to eq([sync_begin, sync_end, "\e[?1049l"])
    expect(out).to include("boom")
  end

  # A terminal that does not know the mode ignores the two marks, so what is left
  # has to be an ordinary frame, sent without waiting for any answer.
  it "sends an ordinary frame between the synchronized marks to a terminal that never answers" do
    out = pty_run(synchronized("hello"), keyboard: :silent)
    expect(out.scan(marks)).to eq([sync_begin, sync_end])
    expect(out.gsub(marks, "")).to eq(pty_run(drawing("hello")))
  end

  it "adds no more than 16 bytes to a synchronized frame" do
    added = pty_run(synchronized("hello")).bytesize - pty_run(drawing("hello")).bytesize
    expect(added).to be_between(1, 16)
  end

  # Nothing resumes the block, so the draw itself never sends the end mark. A
  # terminal left inside an update would not show the screen it gets back.
  it "ends the update of a suspended draw before anything else it gives back" do
    out = pty_run(<<~RUBY)
      t = Ratatui::Terminal.new
      t.enable_bracketed_paste
      Fiber.new { t.draw(synchronized: true) { Fiber.yield } }.resume
    RUBY
    expect(out.scan(/#{marks}|\e\[\?2004l|\e\[\?1049l/)).to eq([sync_begin, sync_end, "\e[?2004l", "\e[?1049l"])
  end

  it "sends no mark when it frees a suspended draw that was not synchronized" do
    out = pty_run(<<~RUBY)
      t = Ratatui::Terminal.new
      t.draw(synchronized: true) { |f| f.area }
      Fiber.new { t.draw { Fiber.yield } }.resume
    RUBY
    expect(out.scan(/#{marks}|\e\[\?1049l/)).to eq([sync_begin, sync_end, "\e[?1049l"])
  end

  it "writes nothing for a synchronized draw on a test terminal" do
    out = pty_run("t = Ratatui::Terminal.test(8, 2); t.draw(synchronized: true) { |f| f.area }; t.close")
    expect(out).to eq("")
  end

  it "keeps everything the frame writes, cursor changes included, between the marks" do
    out = pty_run(<<~RUBY)
      t = Ratatui::Terminal.new
      t.draw(synchronized: true) do |f|
        f.render_widget(Ratatui::Widgets::Paragraph.new("hello"), f.area)
        f.set_cursor_position(3, 1)
      end
      $stdout.write("|drawn|")
      $stdout.flush
      t.close
    RUBY
    frame = out[/\A\e\[\?1049h#{Regexp.escape(sync_begin)}(.*)#{Regexp.escape(sync_end)}\|drawn\|/m, 1]
    expect(frame).to include("hello", "\e[?25h", "\e[2;4H")
  end

  it "rejects arguments it does not know without drawing" do
    terminal = Ratatui::Terminal.test(8, 2)
    drawn = false
    expect { terminal.draw(synchronised: true) { drawn = true } }
      .to raise_error(ArgumentError, "unknown keyword: :synchronised")
    expect { terminal.draw(true) { drawn = true } }
      .to raise_error(ArgumentError, "wrong number of arguments (given 1, expected 0)")
    expect(drawn).to be(false)
  end

  # Points the child's stdout at a file that cannot grow past `limit` bytes, so the
  # write that would pass it fails, and back at the terminal before closing.
  # Returns what reached the terminal, which includes what the draw raised.
  def draw_into_file(path, limit: nil, body: "")
    pty_run(<<~RUBY)
      trap("XFSZ", "IGNORE")
      t = Ratatui::Terminal.new
      terminal = $stdout.dup
      $stdout.reopen(File.open(#{path.inspect}, "w"))
      unlimited, hard = Process.getrlimit(:FSIZE)
      Process.setrlimit(:FSIZE, #{limit.inspect} || unlimited, hard)
      raised = begin
        t.draw(synchronized: true) do |f|
          f.render_widget(Ratatui::Widgets::Paragraph.new("hello"), f.area)
          #{body}
        end
        nil
      rescue RuntimeError => e
        e.message
      end
      Process.setrlimit(:FSIZE, unlimited, hard)
      $stdout.reopen(terminal)
      print "raised=\#{raised.inspect};"
      $stdout.flush
      t.close
    RUBY
  end

  # A file size limit that lets the whole frame through and stops the end mark.
  def limit_before_end_mark(path)
    draw_into_file(path)
    written = File.binread(path)
    expect(written).to start_with(sync_begin).and end_with(sync_end)
    written.bytesize - sync_end.bytesize
  end

  it "raises when the end mark cannot be sent" do
    Tempfile.create("sync-frame") do |file|
      out = draw_into_file(file.path, limit: limit_before_end_mark(file.path))
      expect(File.binread(file.path)).to include("hello").and satisfy { |bytes| !bytes.include?(sync_end) }
      expect(out).to match(/raised=".*File too large/)
    end
  end

  it "keeps the block's exception when the end mark cannot be sent either" do
    Tempfile.create("sync-frame") do |file|
      out = draw_into_file(file.path, limit: limit_before_end_mark(file.path), body: 'raise "boom"')
      expect(File.binread(file.path)).to include("hello").and satisfy { |bytes| !bytes.include?(sync_end) }
      expect(out).to include('raised="boom";')
    end
  end

  # The end mark stays queued behind the output that failed, so it reaches the
  # terminal once stdout works again.
  it "sends the end mark when the drawing itself fails" do
    Tempfile.create("sync-frame") do |file|
      out = draw_into_file(file.path, limit: sync_begin.bytesize)
      expect(File.binread(file.path)).to eq(sync_begin)
      expect(out).to match(/raised=".*File too large/)
      expect(out.scan(/#{marks}|\e\[\?1049l/)).to eq([sync_end, "\e[?1049l"])
    end
  end
end

# REQ-RTUI-2: a mode switch that could not be sent is still undone, and nothing is
# undone that was never sent. stdout is made unwritable by pointing it at a file
# that may not grow.
RSpec.describe "Ratatui::Terminal input modes on a stdout that fails",
               skip: (Gem.win_platform? && "needs a Unix PTY") do
  let(:paste_on) { "\e[?2004h" }
  let(:paste_off) { "\e[?2004l" }
  let(:push) { "\e[>3u" }
  let(:pop) { "\e[<1u" }
  let(:paste) { /\e\[\?2004[hl]/ }
  let(:keyboard) { /\e\[>3u|\e\[<1u/ }
  let(:answer) { "\e[?0u\e[?62c" }

  # A child with `t`, where `broken.call` makes stdout fail, `mend.call` undoes
  # that, and `attempt` gives a call's value or its error message. `report` writes
  # to the terminal itself.
  def failing_stdout(body)
    Tempfile.create("unwritable") do |file|
      script = <<~RUBY
        trap("XFSZ", "IGNORE")
        TERMINAL = $stdout.dup
        TERMINAL.sync = true
        unlimited, hard = Process.getrlimit(:FSIZE)
        broken = lambda do
          $stdout.reopen(File.open(#{file.path.inspect}, "w"))
          Process.setrlimit(:FSIZE, 0, hard)
        end
        mend = lambda do
          Process.setrlimit(:FSIZE, unlimited, hard)
          $stdout.reopen(TERMINAL)
        end
        attempt = lambda do |&call|
          call.call
        rescue RuntimeError => e
          e.message[/File too large|Connection refused/] || e.message
        end
        report = ->(*values) { TERMINAL.write("|\#{values.join(",")}|") }
        t = Ratatui::Terminal.new
        #{body}
      RUBY
      yield script
    end
  end

  def run_failing(body, keyboard: :supported)
    failing_stdout(body) { |script| pty_run(script, keyboard: keyboard) }
  end

  it "turns bracketed paste off after an enable that failed to send" do
    out = run_failing(<<~RUBY)
      broken.call
      failed = attempt.call { t.enable_bracketed_paste }
      mend.call
      t.close
      report.call(failed)
    RUBY
    expect(out).to include("|File too large|")
    expect(out.scan(paste)).to eq([paste_on, paste_off])
  end

  # The terminal answers the query only after stdout has been broken, so that the
  # flags are what fails to send.
  def run_failing_push(after)
    body = <<~RUBY
      asked = Thread.new { attempt.call { t.enable_keyboard_enhancement } }
      sleep 0.3
      broken.call
      TERMINAL.write(#{PtyHelpers::READY.inspect})
      first = asked.value
      #{after}
    RUBY
    failing_stdout(body) { |script| pty_session(script, keyboard: :silent, input: answer) }
  end

  it "pops the keyboard flags after an enable that failed to send" do
    out = run_failing_push(<<~RUBY)
      mend.call
      t.close
      report.call(first)
    RUBY
    expect(out).to include("|File too large|")
    expect(out.scan(keyboard)).to eq([push, pop])
  end

  it "sends an enable once however often it is retried" do
    out = run_failing(<<~RUBY)
      broken.call
      first = attempt.call { t.enable_bracketed_paste }
      second = attempt.call { t.enable_bracketed_paste }
      mend.call
      t.enable_bracketed_paste
      t.close
      report.call(first, second)
    RUBY
    expect(out).to include("|File too large,File too large|")
    expect(out.scan(paste)).to eq([paste_on, paste_off])

    out = run_failing_push(<<~RUBY)
      second = attempt.call { t.enable_keyboard_enhancement }
      mend.call
      third = t.enable_keyboard_enhancement
      t.close
      report.call(first, second, third)
    RUBY
    expect(out).to include("|File too large,File too large,true|")
    expect(out.scan(keyboard)).to eq([push, pop])
  end

  it "sends a disable that failed once, when the terminal closes" do
    out = run_failing(<<~RUBY)
      t.enable_bracketed_paste
      t.enable_keyboard_enhancement
      broken.call
      first = attempt.call { t.disable_bracketed_paste }
      second = attempt.call { t.disable_keyboard_enhancement }
      mend.call
      t.close
      report.call(first, second)
    RUBY
    expect(out).to include("|File too large,File too large|")
    expect(out.scan(paste)).to eq([paste_on, paste_off])
    expect(out.scan(keyboard)).to eq([push, pop])
  end

  # A frame that could not be sent fills stdout's buffer, so what an enable adds
  # may or may not stay in it. Either way no mode is popped that was not pushed.
  it "pops no more than it pushed when stdout was already full of unsent output" do
    full = 'attempt.call { t.draw { |f| f.render_full(("x" * 80 + "\n") * 24) } }'
    out = run_failing(<<~RUBY)
      broken.call
      #{full}
      attempt.call { t.enable_bracketed_paste }
      mend.call
      t.close
    RUBY
    expect(out.scan(paste_on).size).to eq(out.scan(paste_off).size)

    body = <<~RUBY
      asked = Thread.new { attempt.call { t.enable_keyboard_enhancement } }
      sleep 0.3
      broken.call
      #{full}
      TERMINAL.write(#{PtyHelpers::READY.inspect})
      asked.join
      mend.call
      t.close
    RUBY
    out = failing_stdout(body) { |script| pty_session(script, keyboard: :silent, input: answer) }
    expect(out.scan(push).size).to eq(out.scan(pop).size)
  end

  # A connected UDP socket that nothing listens to fails one write after a
  # datagram: the mode reset fails here, and restoring the screen then succeeds.
  it "raises when only turning a mode off fails on close",
     skip: (!RUBY_PLATFORM.include?("linux") && "needs how Linux reports UDP errors") do
    out = run_failing(<<~RUBY)
      require "socket"
      t.enable_bracketed_paste
      port = UDPSocket.open do |taken|
        taken.bind("127.0.0.1", 0)
        taken.addr[1]
      end
      nobody = UDPSocket.new.tap { |socket| socket.connect("127.0.0.1", port) }
      $stdout.reopen(nobody)
      nobody.send("x", 0)
      raised = attempt.call { t.close }
      report.call(raised, t.closed?)
      $stdout.reopen(TERMINAL)
    RUBY
    expect(out).to include("|Connection refused,false|")
  end
end
