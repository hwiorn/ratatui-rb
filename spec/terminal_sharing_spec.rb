# frozen_string_literal: true

require "spec_helper"
require_relative "support/pty"

# Events reads the terminal through a descriptor of its own, so that everything
# else using the terminal is left as it was. Runs the real extension in a PTY.
RSpec.describe "Ratatui::Events sharing the terminal", skip: (Gem.win_platform? && "needs a Unix PTY") do
  let(:ready) { "$stdout.write(#{PtyHelpers::READY.inspect}); $stdout.flush" }
  # Ruby source listing this process's descriptors that are open on /dev/tty.
  let(:tty_descriptors) do
    "(3..64).select { |fd| IO.new(fd, autoclose: false).stat.rdev == File.stat('/dev/tty').rdev rescue false }"
  end

  describe "terminal settings" do
    it "leaves them as it found them" do
      cooked, cooked_after, raw, raw_after, closed = pty_eval(<<~RUBY)
        cooked = `stty -g`
        Ratatui::Events.poll(60)
        cooked_after = `stty -g`
        terminal = Ratatui::Terminal.new
        raw = `stty -g`
        Ratatui::Events.poll(60)
        waiter = Thread.new do
          Ratatui::Events.read
        rescue RuntimeError
          nil
        end
        sleep 0.1
        waiter.raise("stop")
        waiter.join
        raw_after = `stty -g`
        terminal.close
        [cooked, cooked_after, raw, raw_after, `stty -g`]
      RUBY
      expect(raw).not_to eq(cooked)
      expect([cooked_after, raw_after, settled(closed)]).to eq([cooked, raw, settled(cooked)])
    end

    it "changes none of them while it waits" do
      before, during = pty_eval(<<~RUBY)
        terminal = Ratatui::Terminal.new
        before = `stty -g`
        waiter = Thread.new { Ratatui::Events.poll(500) }
        sleep 0.2
        during = `stty -g`
        waiter.join
        terminal.close
        [before, during]
      RUBY
      expect(settled(during)).to eq(settled(before))
    end

    it "does not bring raw mode back when the terminal is closed during a wait" do
      cooked, closed = pty_eval(<<~RUBY)
        cooked = `stty -g`
        terminal = Ratatui::Terminal.new
        waiter = Thread.new { Ratatui::Events.poll(500) }
        sleep 0.1
        terminal.close
        waiter.join
        [cooked, `stty -g`]
      RUBY
      expect(settled(closed)).to eq(settled(cooked))
    end

    # Each change saves the settings during a wait and restores them after it ends.
    {
      "$stdin.cooked" => "$stdin.cooked { sleep 0.5 }",
      "$stdin.noecho" => "$stdin.noecho { sleep 0.5 }",
      "a subprocess using stty" => "system('s=$(stty -g </dev/tty); stty sane </dev/tty; sleep 0.6; stty $s </dev/tty')"
    }.each do |name, change|
      it "keeps what #{name} restores after a wait has ended" do
        before, after = pty_eval(<<~RUBY)
          require "io/console"
          $stdin.raw!
          before = `stty -g`
          waiter = Thread.new { Ratatui::Events.poll(300) }
          sleep 0.12
          #{change}
          waiter.join
          Ratatui::Events.poll(100)
          [before, `stty -g`]
        RUBY
        expect(settled(after)).to eq(settled(before))
      end
    end
  end

  describe "standard streams" do
    it "leaves stdin, stdout and stderr in blocking mode" do
      flags = pty_eval(<<~RUBY)
        require "fcntl"
        terminal = Ratatui::Terminal.new
        Ratatui::Events.poll(10)
        flags = [$stdin, $stdout, $stderr].map { |io| io.fcntl(Fcntl::F_GETFL) & Fcntl::O_NONBLOCK }
        terminal.close
        flags
      RUBY
      expect(flags).to eq([0, 0, 0])
    end

    it "gives stdin back after opening its reader" do
      tty, key = pty_eval(<<~RUBY, input: "x")
        require "io/console"
        $stdin.raw!
        Ratatui::Events.poll(10)
        #{ready}
        [$stdin.tty?, $stdin.getc]
      RUBY
      expect([tty, key]).to eq([true, "x"])
    end
  end

  # Too few descriptors are left for crossterm's reader, which cannot be made twice.
  it "reports a reader that failed to open the same way every time and keeps stdin" do
    first, second, tty, key = pty_eval(<<~RUBY, input: "x")
      require "io/console"
      $stdin.raw!
      free = File.open(File::NULL, &:fileno)
      limit, hard = Process.getrlimit(:NOFILE)
      Process.setrlimit(:NOFILE, free + 2, hard)
      message = -> { begin; Ratatui::Events.poll(10); rescue RuntimeError => e; e.message; end }
      first = message.call
      Process.setrlimit(:NOFILE, limit, hard)
      second = message.call
      #{ready}
      [first, second, $stdin.tty?, $stdin.getc]
    RUBY
    expect(first).to be_a(String)
    expect([second, tty, key]).to eq([first, true, "x"])
  end

  # The process is controlled by one PTY and has a second one as stdin, where the
  # terminal modes go: "s" is typed on that one and "c" on the controlling one.
  it "reads the terminal on stdin when that is not the controlling one" do
    keys = pty_eval(<<~RUBY, input: "c")
      require "io/console"
      require "pty"
      $stdin.raw!
      master, slave = PTY.open
      $stdin.reopen(slave)
      $stdin.raw!
      Ratatui::Events.poll(10)
      #{ready}
      sleep 0.2
      master.write("s")
      keys = +""
      keys << Ratatui::Events.read.fetch(:key) while Ratatui::Events.poll(500)
      keys
    RUBY
    expect(keys).to eq("s")
  end

  it "answers poll and read without a controlling terminal" do
    controlled, idle, arrived, event = pty_eval(<<~RUBY, input: "x")
      require "io/console"
      $stdin.raw!
      from_child, to_parent = IO.pipe
      pid = fork do
        Process.setsid
        controlled = begin
          File.open("/dev/tty").close
          true
        rescue SystemCallError
          false
        end
        idle = Ratatui::Events.poll(50)
        #{ready}
        arrived = Ratatui::Events.poll(3000)
        event = Ratatui::Events.read if arrived
        to_parent.write(Marshal.dump([controlled, idle, arrived, event]))
        to_parent.close
        exit!
      end
      to_parent.close
      # It left this process group, so it is ended here if it hangs.
      Process.kill(:KILL, pid) unless IO.select([from_child], nil, nil, 10)
      report = Marshal.load(from_child.read)
      Process.wait(pid)
      report
    RUBY
    expect([controlled, idle, arrived]).to eq([false, false, true])
    expect(event).to eq(type: :key, key: "x", modifiers: [], kind: :press)
  end

  it "answers false from a background process group without stopping it" do
    state, output = pty_eval(<<~RUBY)
      terminal = Ratatui::Terminal.new
      child = IO.popen([#{RbConfig.ruby.inspect}, "-I", #{PtyHelpers::LIB.inspect}, "-r", "ratatui", "-e",
                        "print Ratatui::Events.poll(200).inspect"], pgroup: true, err: [:child, :out])
      # It has its own process group, so it is ended here if it stops or hangs.
      deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 10
      sleep 0.02 until (ended = Process.wait2(child.pid, Process::WNOHANG | Process::WUNTRACED)) ||
                       Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline
      status = ended&.last
      if status.nil? || status.stopped?
        Process.kill(:KILL, child.pid)
        Process.wait(child.pid)
      end
      state = status.nil? ? "hung" : status.stopped? ? "stopped" : status.exitstatus
      output = state == 0 ? child.read : ""
      terminal.close
      [state, output]
    RUBY
    expect([state, output]).to eq([0, "false"])
  end

  describe "child processes" do
    it "keeps the reader's descriptor out of spawned, system and forked children" do
      own, spawned, run, forked = pty_eval(<<~RUBY)
        require "tempfile"
        terminal = Ratatui::Terminal.new
        Ratatui::Events.poll(10)
        own = #{tty_descriptors}
        report = Tempfile.create("descriptors").path
        list = "File.write(ARGV[0], (#{tty_descriptors}).inspect)"
        command = [#{RbConfig.ruby.inspect}, "--disable-gems", "-e", list, report]
        spawned = (Process.wait(Process.spawn(*command, close_others: false)); File.read(report))
        run = (system(*command, close_others: false); File.read(report))
        forked = (Process.wait(fork { exec(*command, close_others: false) }); File.read(report))
        File.unlink(report)
        terminal.close
        [own.size, spawned, run, forked]
      RUBY
      expect(own).to eq(1)
      expect([spawned, run, forked]).to eq(["[]", "[]", "[]"])
    end

    it "leaves every key to a program run while the terminal is closed and nothing polls" do
      typed = ("a".."z").cycle.first(600).join
      received = pty_eval(<<~RUBY, input: typed)
        terminal = Ratatui::Terminal.new
        Ratatui::Events.poll(10)
        terminal.close
        editor = 'STDIN.raw { $stderr.write(#{PtyHelpers::READY.inspect}); $stdout.write(STDIN.read(600)) }'
        IO.popen([#{RbConfig.ruby.inspect}, "--disable-gems", "-rio/console", "-e", editor], &:read)
      RUBY
      expect(received).to eq(typed)
    end
  end
end
