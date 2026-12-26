# frozen_string_literal: true

require "spec_helper"
require "tempfile"
require_relative "support/pty"

# Terminal#enable_mouse turns mouse reporting on for the terminal it draws on, and
# whatever it turned on is turned off again. Runs the real extension in a PTY.
RSpec.describe "Ratatui::Terminal mouse modes", skip: (Gem.win_platform? && "needs a Unix PTY") do
  let(:enter) { "\e[?1049h" }
  let(:leave) { "\e[?1049l" }
  # Press and release, drag, then SGR coordinates; off in the reverse order.
  let(:drag_on) { "\e[?1000h\e[?1002h\e[?1006h" }
  let(:drag_off) { "\e[?1006l\e[?1002l\e[?1000l" }
  # The same with movement without a button.
  let(:all_on) { "\e[?1000h\e[?1002h\e[?1003h\e[?1006h" }
  let(:all_off) { "\e[?1006l\e[?1003l\e[?1002l\e[?1000l" }
  let(:mouse) { Regexp.union(drag_on, drag_off, all_on, all_off) }
  # Asks the terminal to answer once it has handled what was sent before.
  let(:question) { "\e[c" }

  it "turns drag reporting on and off again on close, and writes nothing else" do
    out = pty_run("t = Ratatui::Terminal.new; t.enable_mouse; t.close")
    expect(out).to eq(enter + drag_on + drag_off + question + leave)
  end

  it "asks for movement without a button only with motion: :all" do
    out = pty_run("t = Ratatui::Terminal.new; t.enable_mouse(motion: :all); t.close")
    expect(out).to eq(enter + all_on + all_off + question + leave)
  end

  it "turns reporting off early, once" do
    out = pty_run(<<~RUBY)
      t = Ratatui::Terminal.new
      t.disable_mouse
      t.enable_mouse(motion: :drag)
      t.disable_mouse
      t.disable_mouse
      print "|"
      t.close
    RUBY
    expect(out).to eq(enter + drag_on + drag_off + "|" + leave)
  end

  it "writes nothing when enabled again the same way" do
    out = pty_run("t = Ratatui::Terminal.new; t.enable_mouse; t.enable_mouse(motion: :drag); t.close")
    expect(out).to eq(enter + drag_on + drag_off + question + leave)
  end

  # xterm keeps one tracking mode: resetting any of them ends tracking, so a
  # change of motion turns the old set off before the new one goes on.
  it "ends in the last motion asked for, with nothing left on" do
    out = pty_run(<<~RUBY)
      t = Ratatui::Terminal.new
      t.enable_mouse(motion: :drag)
      t.enable_mouse(motion: :all)
      t.enable_mouse(motion: :drag)
      t.close
    RUBY
    expect(out).to eq(enter + drag_on + drag_off + all_on + all_off + drag_on + drag_off + question + leave)
  end

  it "turns the mouse off first, then the other modes, then leaves the screen" do
    out = pty_run(<<~RUBY)
      t = Ratatui::Terminal.new
      t.enable_bracketed_paste
      t.enable_keyboard_enhancement
      t.enable_mouse(motion: :all)
      t.close
      t.close
    RUBY
    after_enable = out.byteslice(out.index(all_on) + all_on.bytesize..)
    expect(after_enable).to eq("#{all_off}\e[<1u\e[?2004l#{question}#{leave}")
  end

  it "turns the mouse off when the program ends in an exception" do
    out = pty_run('t = Ratatui::Terminal.new; t.enable_mouse; raise "boom"', status: 1)
    expect(out.scan(mouse)).to eq([drag_on, drag_off])
    expect(out).to include("boom")
  end

  # ratatui's panic hook leaves the screen; the modes go off as the process exits.
  # A gauge over 100% is a panic inside ratatui that Ruby code can cause.
  it "turns the mouse off when the program ends in a panic" do
    out = pty_run("t = Ratatui::Terminal.new; t.enable_mouse; Ratatui::Widgets::Gauge.new.percent(200)", status: 1)
    expect(out).to include("panicked")
    expect(out.scan(mouse)).to eq([drag_on, drag_off])
  end

  it "turns the mouse on and off with each terminal of a suspend and reopen" do
    out = pty_run(<<~RUBY)
      t = Ratatui::Terminal.new
      t.enable_mouse
      t.close
      t = Ratatui::Terminal.new
      t.enable_mouse(motion: :all)
      t.close
    RUBY
    expect(out).to eq(enter + drag_on + drag_off + question + leave + enter + all_on + all_off + question + leave)
  end

  it "reports what the mouse does as events" do
    events = pty_eval(<<~RUBY, input: "\e[<0;5;3M\e[<32;6;3M\e[<0;6;3m\e[<64;1;1M")
      t = Ratatui::Terminal.new
      t.enable_mouse
      $stdout.write(#{PtyHelpers::READY.inspect})
      $stdout.flush
      events = []
      events << Ratatui::Events.read while Ratatui::Events.poll(events.empty? ? 5000 : 200)
      t.close
      events.map { |event| event.values_at(:type, :action, :column, :row) }
    RUBY
    expect(events).to eq([[:mouse, :down, 4, 2], [:mouse, :drag, 5, 2], [:mouse, :up, 5, 2], [:mouse, :scroll_up, 0, 0]])
  end

  # What waits to be read after close, for up to half a second.
  let(:read_left) do
    "require \"io/wait\"; $stdin.raw { $stdin.wait_readable(0.5) ? $stdin.readpartial(100) : \"\" }"
  end

  # A terminal sends no report once it has handled the switch off, so what it had
  # sent comes before its answer. close reads up to the answer and no further:
  # reports and whatever was typed before it are discarded, what follows stays.
  it "discards what is on its way when it turns the mouse off" do
    left = pty_eval(<<~RUBY, late: "\e[<0;5;3mab\e[<64;1;1M", input: "x")
      require "io/console"
      t = Ratatui::Terminal.new
      t.enable_mouse
      t.close
      $stdout.write(#{PtyHelpers::READY.inspect})
      $stdout.flush
      sleep 0.5
      #{read_left}
    RUBY
    expect(left).to eq("x")
  end

  it "stops waiting as soon as the terminal answers", :native_speed do
    seconds = pty_eval(<<~RUBY)
      t = Ratatui::Terminal.new
      t.enable_mouse
      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      t.close
      Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
    RUBY
    expect(seconds).to be < 0.5
  end

  def closed_on_a_silent_terminal
    pty_eval(<<~RUBY, keyboard: :silent)
      t = Ratatui::Terminal.new
      t.enable_mouse
      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      t.close
      Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
    RUBY
  end

  it "waits half a second for a terminal that does not answer before it closes" do
    expect(closed_on_a_silent_terminal).to be >= 0.5
  end

  it "closes within a second on a terminal that does not answer", :native_speed do
    expect(closed_on_a_silent_terminal).to be < 1
  end

  it "neither asks nor reads when the mouse was not on" do
    typed = pty_eval(<<~RUBY, input: "zz")
      require "io/console"
      t = Ratatui::Terminal.new
      t.enable_mouse
      t.disable_mouse
      $stdout.write(#{PtyHelpers::READY.inspect})
      $stdout.flush
      sleep 0.5
      t.close
      #{read_left}
    RUBY
    expect(typed).to eq("zz")
    expect(pty_run("t = Ratatui::Terminal.new; t.close")).to eq(enter + leave)
  end

  # What a program does to keep late reports off the shell: turn the mouse off,
  # read what arrives until the terminal is quiet, then close.
  it "delivers a report that arrives after disable_mouse as an event" do
    seen = pty_eval(<<~RUBY, input: "\e[<0;5;3M")
      t = Ratatui::Terminal.new
      t.enable_mouse
      t.disable_mouse
      $stdout.write(#{PtyHelpers::READY.inspect})
      $stdout.flush
      events = []
      events << Ratatui::Events.read[:type] while Ratatui::Events.poll(events.empty? ? 5000 : 200)
      t.close
      events
    RUBY
    expect(seen).to eq([:mouse])
  end

  # Runs `body` with a terminal `t` where `broken.call` makes writes to stdout fail
  # and `mend.call` undoes that.
  def failing_stdout(body)
    Tempfile.create("unwritable") do |file|
      pty_run(<<~RUBY)
        trap("XFSZ", "IGNORE")
        terminal = $stdout.dup
        unlimited, hard = Process.getrlimit(:FSIZE)
        broken = -> { $stdout.reopen(File.open(#{file.path.inspect}, "w")); Process.setrlimit(:FSIZE, 0, hard) }
        mend = -> { Process.setrlimit(:FSIZE, unlimited, hard); $stdout.reopen(terminal) }
        attempt = ->(call) do
          call.call
        rescue RuntimeError => e
          e.message[/File too large/] || e.message
        end
        report = ->(*values) { terminal.write("|\#{values.join(",")}|"); terminal.flush }
        t = Ratatui::Terminal.new
        #{body}
      RUBY
    end
  end

  it "turns off a mouse mode whose enable failed to send" do
    out = failing_stdout(<<~RUBY)
      broken.call
      failed = attempt.call(-> { t.enable_mouse })
      mend.call
      t.close
      report.call(failed)
    RUBY
    expect(out).to include("|File too large|")
    expect(out.scan(mouse)).to eq([drag_on, drag_off])
  end

  it "resets everything on a second close when the first could not write" do
    out = failing_stdout(<<~RUBY)
      t.enable_bracketed_paste
      t.enable_mouse
      broken.call
      failed = attempt.call(-> { t.close })
      mend.call
      t.close
      report.call(failed, t.closed?)
    RUBY
    expect(out).to include("|File too large,true|")
    expect(out.scan(mouse)).to eq([drag_on, drag_off])
    expect(out.scan("\e[?2004l").size).to eq(1)
  end

  it "raises with the reason when the mouse cannot be switched" do
    out = failing_stdout(<<~RUBY)
      broken.call
      enabled = attempt.call(-> { t.enable_mouse(motion: :all) })
      mend.call
      t.enable_mouse(motion: :all)
      broken.call
      disabled = attempt.call(-> { t.disable_mouse })
      mend.call
      t.close
      report.call(enabled, disabled)
    RUBY
    expect(out).to include("|File too large,File too large|")
    expect(out.scan(mouse)).to eq([all_on, all_off])
  end

  # Events.enable_mouse is the older, module level call. It is not remembered.
  it "leaves Events.enable_mouse and disable_mouse as they were" do
    out = pty_run("t = Ratatui::Terminal.new; Ratatui::Events.enable_mouse; " \
                  "print '|'; Ratatui::Events.disable_mouse; t.close")
    expect(out).to eq("#{enter}\e[?1000h\e[?1002h\e[?1003h\e[?1015h\e[?1006h|" \
                      "\e[?1006l\e[?1015l\e[?1003l\e[?1002l\e[?1000l#{leave}")
  end

  it "writes nothing for a test terminal" do
    script = "t = Ratatui::Terminal.test(8, 2); t.enable_mouse(motion: :all); t.disable_mouse; t.close"
    expect(pty_run(script)).to eq("")
  end

  it "rejects a motion it does not know, and other arguments" do
    terminal = Ratatui::Terminal.test(8, 2)
    [:none, "drag", nil].each do |motion|
      expect { terminal.enable_mouse(motion: motion) }.to raise_error(ArgumentError, /:drag or :all/)
    end
    expect { terminal.enable_mouse(:all) }.to raise_error(ArgumentError, /wrong number of arguments/)
    expect { terminal.enable_mouse(hover: true) }.to raise_error(ArgumentError, "unknown keyword: :hover")
  end

  it "raises on a closed terminal and inside a draw block" do
    terminal = Ratatui::Terminal.test(8, 2)
    terminal.draw do
      expect { terminal.enable_mouse }.to raise_error(RuntimeError, "Terminal is busy inside a draw block")
    end
    terminal.close
    %i[enable_mouse disable_mouse].each do |method|
      expect { terminal.public_send(method) }.to raise_error(RuntimeError, "Terminal is closed")
    end
  end

  # crossterm reads the terminal 1024 bytes at a time, so after one event it holds
  # the rest of that chunk, which ends inside a report: these are 13 bytes long.
  it "leaves no report, and no half of one, behind for the terminal opened next" do
    events = pty_eval(<<~RUBY, input: ["\e[<35;100;50M" * 300, "qqqxyzmabc"])
      t = Ratatui::Terminal.new
      t.enable_mouse(motion: :all)
      $stdout.write(#{PtyHelpers::READY.inspect})
      $stdout.flush
      IO.select([$stdin], nil, nil, 5)
      sleep 0.2
      Ratatui::Events.read
      t.close
      t = Ratatui::Terminal.new
      events = []
      events << Ratatui::Events.read while events.size < 10 && Ratatui::Events.poll(2000)
      t.close
      events.map { |event| event.values_at(:type, :key, :modifiers) }
    RUBY
    expect(events).to eq("qqqxyzmabc".chars.map { |key| [:key, key, []] })
  end

  # A terminal's own path can be closed to this process, as after `su other`,
  # while /dev/tty still opens.
  describe "when the terminal's path cannot be opened", skip: (Process.uid.zero? && "root opens any file") do
    it "reads the reports away through /dev/tty" do
      left = pty_eval(<<~RUBY, late: "\e[<0;5;3mab", input: "x")
        require "io/console"
        File.chmod(0, `tty`.chomp)
        t = Ratatui::Terminal.new
        t.enable_mouse
        Ratatui::Events.poll(1)
        t.close
        $stdout.write(#{PtyHelpers::READY.inspect})
        $stdout.flush
        sleep 0.5
        #{read_left}
      RUBY
      expect(left).to eq("x")
    end

    it "closes without asking when nothing at all can be opened" do
      out = pty_run(<<~RUBY)
        t = Ratatui::Terminal.new
        t.enable_mouse
        soft, hard = Process.getrlimit(:NOFILE)
        Process.setrlimit(:NOFILE, 3, hard)
        raised = begin
          t.close
          nil
        rescue RuntimeError => e
          e.message
        end
        Process.setrlimit(:NOFILE, soft, hard)
        print "closed=\#{t.closed?} raised=\#{raised.inspect};"
      RUBY
      expect(out).to eq(enter + drag_on + drag_off + leave + "closed=true raised=nil;")
    end
  end

  def closed_while_others_run
    pty_eval(<<~RUBY, keyboard: :silent)
      clock = -> { Process.clock_gettime(Process::CLOCK_MONOTONIC) }
      t = Ratatui::Terminal.new
      t.enable_mouse
      handled = nil
      trap(:USR1) { handled ||= clock.call }
      ticks = 0
      ticker = Thread.new { loop { sleep 0.01; ticks += 1 } }
      # Ticks a second in a plain sleep, to compare with: how soon the thread
      # wakes is up to the timers of the machine.
      from, before = clock.call, ticks
      sleep 0.8
      alone = (ticks - before) / (clock.call - from)
      sender = Thread.new { sleep 0.2; Process.kill(:USR1, Process.pid) }
      before = ticks
      started = clock.call
      t.close
      finished = clock.call
      during = (ticks - before) / (finished - started)
      sender.join
      ticker.kill
      [alone, during, handled - started, finished - started]
    RUBY
  end

  it "runs a signal handler while close waits" do
    _, _, handled, took = closed_while_others_run
    expect(handled).to be < took
    expect(took).to be >= 0.5
  end

  it "lets other threads and signal handlers run while close waits", :native_speed do
    alone, during, handled, took = closed_while_others_run
    expect(alone).to be > 0
    expect(during).to be >= alone / 2, "ticks a second: #{during} waiting, #{alone} sleeping"
    expect(handled).to be < 0.5
    expect(took).to be_between(0.5, 1)
  end

  it "raises an interrupt only once the terminal is restored" do
    out = pty_run(<<~RUBY, keyboard: :silent)
      t = Ratatui::Terminal.new
      t.enable_mouse
      main = Thread.current
      Thread.new { sleep 0.2; main.raise("stop") }
      message = begin
        t.close
        sleep 1
        "no interrupt"
      rescue RuntimeError => e
        e.message
      end
      print "|\#{message} closed=\#{t.closed?}"
    RUBY
    expect(out).to eq(enter + drag_on + drag_off + question + leave + "|stop closed=true")
  end

  it "refuses other calls while close waits" do
    refused = pty_eval(<<~RUBY, keyboard: :silent)
      t = Ratatui::Terminal.new
      t.enable_mouse
      other = Thread.new do
        sleep 0.2
        %i[enable_mouse close].map do |method|
          t.public_send(method)
          "ran"
        rescue RuntimeError => e
          e.message
        end
      end
      t.close
      other.value
    RUBY
    expect(refused).to eq(["Terminal is closing"] * 2)
  end

  # The close under way would leave the alternate screen and raw mode from under
  # a terminal opened meanwhile.
  it "refuses a new terminal while another of the process is closing" do
    refused, later = pty_eval(<<~RUBY, keyboard: :silent)
      t = Ratatui::Terminal.new
      t.enable_mouse
      other = Thread.new do
        sleep 0.2
        Ratatui::Terminal.new
        "opened"
      rescue RuntimeError => e
        e.message
      end
      t.close
      refused = other.value
      later = Ratatui::Terminal.new
      later.close
      [refused, later.closed?]
    RUBY
    expect(refused).to eq("Terminal is closing")
    expect(later).to be(true)
  end

  it "opens a new terminal after a close that raised" do
    out = failing_stdout(<<~RUBY)
      t.enable_mouse
      broken.call
      failed = attempt.call(-> { t.close })
      mend.call
      opened = attempt.call(-> { Ratatui::Terminal.new.close })
      t.close
      report.call(failed, opened.inspect)
    RUBY
    expect(out).to include("|File too large,nil|")
  end

  # The child inherits the terminal as the closing thread left it, held and marked.
  it "lets a child forked while another thread closes leave the terminal alone" do
    said, success = pty_eval(<<~RUBY, keyboard: :silent)
      t = Ratatui::Terminal.new
      t.enable_mouse
      reader, writer = IO.pipe
      forker = Thread.new do
        sleep 0.2
        pid = fork do
          said = [-> { t.close }, -> { Ratatui::Terminal.new.close }].map do |call|
            call.call
            "ran"
          rescue RuntimeError => e
            e.message
          end
          writer.write(Marshal.dump(said))
          exit
        end
        Process.wait2(pid).last.success?
      end
      t.close
      success = forker.value
      writer.close
      [Marshal.load(reader.read), success]
    RUBY
    expect(said).to eq(["ran", "ran"])
    expect(success).to be(true)
  end

  # Where Ruby frees the terminal at exit (3.1 and 4.0 do), the screen is given
  # back although the block still holds the terminal and can never be resumed.
  it "gives the screen back at exit although a draw block is still suspended" do
    drawing = <<~RUBY
      t = Ratatui::Terminal.new
      t.enable_bracketed_paste
      t.enable_mouse
      Fiber.new { t.draw { |frame| Fiber.yield } }.resume
    RUBY
    out = pty_run(<<~RUBY)
      before = `stty -g`
      system(RbConfig.ruby, "-I", #{PtyHelpers::LIB.inspect}, "-r", "ratatui", "-e", #{drawing.inspect})
      print Marshal.dump([before, `stty -g`]).unpack1("H*")
    RUBY
    modes = enter + "\e[?2004h" + drag_on + drag_off + "\e[?2004l" + question + leave
    expect(out).to start_with(modes)
    before, after = Marshal.load([out.delete_prefix(modes)].pack("H*"))
    expect(settled(after)).to eq(settled(before))
  end

  it "is left alone by a forked child that exits or closes" do
    out = pty_run(<<~RUBY)
      t = Ratatui::Terminal.new
      t.enable_mouse
      t.draw { |frame| frame.render_full("x") }
      before = `stty -g`
      print "FORK;"
      $stdout.flush
      Process.wait(fork { exit })
      Process.wait(fork { t.close })
      print "JOINED;"
      $stdout.flush
      same = `stty -g` == before
      t.close
      print "same=\#{same}"
    RUBY
    expect(out[/FORK;(.*)JOINED;/m, 1]).to eq("")
    expect(out).to include("JOINED;#{drag_off}#{question}#{leave}\e[?25hsame=true")
  end
end
