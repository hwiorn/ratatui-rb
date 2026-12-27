# frozen_string_literal: true

require "tempfile"
require_relative "support/pty"

# A terminal window that is closed, or a lost SSH session, leaves stdout and stderr
# pointing at a terminal that fails every write. The process must still end on its
# own terms: it must never be aborted while it frees the Ratatui::Terminal.
RSpec.describe "Ratatui::Terminal when the terminal goes away",
               skip: (Gem.win_platform? && "needs a Unix PTY") do
  let(:hangup) { Signal.list.fetch("HUP") }

  # A child with `t`, one frame drawn, that says it is ready and then runs `body`.
  # `gone?` waits for the hangup and `report` names a file it can still write to.
  def child(report, body)
    <<~RUBY
      Process.setrlimit(:CORE, 0)
      report = #{report.inspect}
      gone = -> { IO.select([$stdin], nil, nil, 20) ? true : false }
      t = Ratatui::Terminal.new
      frame = ->(f) { f.render_widget(Ratatui::Widgets::Paragraph.new("hello"), f.area) }
      t.draw(&frame)
      ready = lambda do
        $stdout.write(#{PtyHelpers::READY.inspect})
        $stdout.flush
      end
      #{body}
    RUBY
  end

  # Runs the child on a PTY, closes the master side once the child is ready, and
  # returns how the child ended and what it wrote to its report file.
  def hang_up(body)
    Tempfile.create("hangup") do |file|
      reader, writer, pid = PTY.spawn(RbConfig.ruby, "-I", PtyHelpers::LIB, "-r", "ratatui", "-e",
                                      child(file.path, body))
      begin
        reader.winsize = [24, 80]
        expect(read_until_ready(reader)).to include("hello")
        reader.close
        writer.close
        status = wait_for(pid)
        pid = nil
        [status, File.read(file.path)]
      ensure
        if pid
          Process.kill(:KILL, -pid)
          Process.wait(pid)
        end
        reader.close
        writer.close
      end
    end
  end

  def read_until_ready(reader)
    output = "".b
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + PtyHelpers::TIMEOUT
    until output.include?(PtyHelpers::READY)
      left = deadline - Process.clock_gettime(Process::CLOCK_MONOTONIC)
      raise "PTY child not ready: #{output.inspect}" unless left.positive? && IO.select([reader], nil, nil, left)

      output << reader.readpartial(65_536)
    end
    output
  end

  def wait_for(pid)
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + PtyHelpers::TIMEOUT
    loop do
      _, status = Process.wait2(pid, Process::WNOHANG)
      return status if status
      raise "PTY child still running after the hangup" if Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline

      sleep 0.01
    end
  end

  # How `ensure close` ends depends on what close raises, so only an abort or
  # another signal is wrong here.
  def expect_an_orderly_end(status)
    expect(status.exited? || status.termsig == hangup).to be(true), "child ended with #{status.inspect}"
  end

  it "ends by the hangup signal, not by an abort, when SIGHUP has its default action" do
    status, = hang_up("ready.call; sleep 20")
    expect(status.termsig).to eq(hangup), "child ended with #{status.inspect}"
  end

  it "ends a waiting event read on a lost PTY despite ignored SIGHUP" do
    status, report = hang_up(<<~RUBY)
      require "timeout"
      trap("HUP", "IGNORE")
      Ratatui::Events.poll(0)
      ready.call
      begin
        Timeout.timeout(2) { Ratatui::Events.read }
      rescue Timeout::Error
        File.write(report, "timeout")
      rescue RuntimeError, IOError
        File.write(report, "disconnected")
      end
    RUBY
    expect(status.success?).to be(true)
    expect(report).to eq("disconnected")
  end

  it "exits successfully when SIGHUP is ignored" do
    status, report = hang_up(<<~RUBY)
      trap("HUP", "IGNORE")
      ready.call
      File.write(report, gone.call)
    RUBY
    expect(report).to eq("true")
    expect(status.success?).to be(true), "child ended with #{status.inspect}"
  end

  it "exits successfully when SIGHUP is trapped" do
    status, report = hang_up(<<~RUBY)
      trapped = false
      trap("HUP") { trapped = true }
      ready.call
      2000.times { trapped ? break : sleep(0.01) }
      File.write(report, trapped)
    RUBY
    expect(report).to eq("true")
    expect(status.success?).to be(true), "child ended with #{status.inspect}"
  end

  it "does not abort when the hangup signal unwinds into `ensure close`" do
    status, = hang_up(<<~RUBY)
      begin
        ready.call
        sleep 20
      ensure
        t.close
      end
    RUBY
    expect_an_orderly_end(status)
  end

  it "does not abort when `ensure close` runs on a terminal whose SIGHUP was ignored" do
    status, = hang_up(<<~RUBY)
      trap("HUP", "IGNORE")
      begin
        ready.call
        gone.call
      ensure
        t.close
      end
    RUBY
    expect_an_orderly_end(status)
  end

  it "exits successfully when the terminal goes away after close" do
    status, report = hang_up(<<~RUBY)
      trap("HUP", "IGNORE")
      t.close
      ready.call
      File.write(report, gone.call)
    RUBY
    expect(report).to eq("true")
    expect(status.success?).to be(true), "child ended with #{status.inspect}"
  end

  it "exits successfully after a draw on the vanished terminal raises" do
    status, report = hang_up(<<~RUBY)
      trap("HUP", "IGNORE")
      ready.call
      gone.call
      begin
        t.draw(&frame)
      rescue RuntimeError
        File.write(report, "draw raised")
      end
    RUBY
    expect(report).to eq("draw raised")
    expect(status.success?).to be(true), "child ended with #{status.inspect}"
  end

  it "does not abort while a synchronized draw block is suspended in a fiber" do
    status, = hang_up(<<~RUBY)
      Fiber.new { t.draw(synchronized: true) { Fiber.yield } }.resume
      ready.call
      sleep 20
    RUBY
    expect(status.termsig).to eq(hangup), "child ended with #{status.inspect}"
  end

  it "lets a child forked after the hangup exit successfully" do
    status, report = hang_up(<<~RUBY)
      trap("HUP", "IGNORE")
      ready.call
      gone.call
      _, forked = Process.wait2(fork {})
      File.write(report, forked.success?)
    RUBY
    expect(report).to eq("true")
    expect(status.success?).to be(true), "child ended with #{status.inspect}"
  end

  it "does not abort when only hide_cursor had hidden the cursor" do
    status, = hang_up(<<~RUBY)
      t.draw { |f| f.set_cursor_position(1, 1) }
      t.hide_cursor
      ready.call
      sleep 20
    RUBY
    expect(status.termsig).to eq(hangup), "child ended with #{status.inspect}"
  end

  it "reports only its own restore failure when stderr still works" do
    status, report = hang_up(<<~RUBY)
      trap("HUP", "IGNORE")
      $stderr.reopen(report, "w")
      ready.call
      gone.call
    RUBY
    expect(report).to start_with("ratatui-rb: terminal restore failed: ")
    expect(report.lines.size).to eq(1)
    expect(status.success?).to be(true), "child ended with #{status.inspect}"
  end
end

# On a working terminal, freeing a Ratatui::Terminal shows the cursor only if a draw
# or hide_cursor left it hidden, so nothing else gains output.
RSpec.describe "Ratatui::Terminal freeing the cursor", skip: (Gem.win_platform? && "needs a Unix PTY") do
  let(:show) { "\e[?25h" }

  def after_leaving(body)
    pty_run("t = Ratatui::Terminal.new\n#{body}\n").split("\e[?1049l", 2).last
  end

  {
    "a draw that placed no cursor" => "t.draw { |f| f.area }",
    "hide_cursor" => "t.hide_cursor",
    "a draw after one that placed the cursor" => "t.draw { |f| f.set_cursor_position(1, 1) }; t.draw { |f| f.area }"
  }.each do |name, body|
    it "shows the cursor hidden by #{name}" do
      expect(after_leaving("#{body}\nt.close")).to eq(show)
      expect(after_leaving(body)).to eq(show)
    end
  end

  it "shows the cursor in close, before anything the program prints next" do
    body = "t.draw { |f| f.area }\nt.close\n$stdout.write('PROMPT')\n$stdout.flush"
    expect(after_leaving(body)).to eq("#{show}PROMPT")
  end

  {
    "nothing was drawn" => "",
    "the last draw placed the cursor" => "t.draw { |f| f.area }; t.draw { |f| f.set_cursor_position(1, 1) }",
    "show_cursor ran after a draw" => "t.draw { |f| f.area }; t.show_cursor",
    "show_cursor ran after hide_cursor" => "t.hide_cursor; t.show_cursor"
  }.each do |name, body|
    it "writes nothing more when #{name}" do
      expect(after_leaving("#{body}\nt.close")).to eq("")
      expect(after_leaving(body)).to eq("")
    end
  end
end

RSpec.describe "supervised terminal", skip: Gem.win_platform? do
  # allium:bounded-recovery
  it "recovers input mode when PTY output is suspended", skip: !RUBY_PLATFORM.include?("linux") do
    Tempfile.create("supervision") do |report|
      body = <<~'CHILD'
        terminal = Ratatui::Terminal.new
        terminal.hide_cursor
        # Linux TCXONC, TCOOFF: deterministic backpressure even for a short reset.
        File.open("/dev/tty", "w") { |tty| tty.ioctl(0x540A, 0) }
        Process.kill(:KILL, Process.pid)
      CHILD
      script = <<~RUBY
        before = `stty -g`
        status = Ratatui::Terminal.supervise(RbConfig.ruby, "-I", #{PtyHelpers::LIB.inspect},
                                             "-rratatui", "-e", #{body.inspect})
        sent = File.open("/dev/tty", "w") { |tty| tty.write_nonblock("x", exception: false) }
        File.write(#{report.path.inspect}, [status.termsig, before == `stty -g`, sent].join(":"))
      RUBY
      PTY.spawn(RbConfig.ruby, "-I", PtyHelpers::LIB, "-rratatui", "-e", script) do |_reader, writer, pid|
        writer.winsize = [24, 80]
        deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 5
        until Process.wait(pid, Process::WNOHANG)
          if Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline
            Process.kill(:KILL, pid)
            Process.wait(pid)
            raise "supervisor blocked on output"
          end
          sleep 0.02
        end
      end
      expect(File.read(report.path)).to eq("9:true:1")
    end
  end

  # allium:terminal-recovery
  { "Process.kill(:KILL, Process.pid)" => 9, "raise NoMemoryError" => 1, "exit! 0" => 0 }.each do |action, code|
    it "restores the shell after #{action}" do
      script = <<~RUBY
        before = `stty -g`
        body = 't = Ratatui::Terminal.new; t.hide_cursor; t.enable_bracketed_paste; #{action}'
        status = Ratatui::Terminal.supervise(RbConfig.ruby, "-I", #{PtyHelpers::LIB.inspect}, "-rratatui", "-e", body)
        puts "RESULT:%s|%s|%s" % [status.termsig || status.exitstatus, before.strip, `stty -g`.strip]
      RUBY
      output = +"".b
      PTY.spawn(RbConfig.ruby, "-I", PtyHelpers::LIB, "-rratatui", "-e", script) do |reader, writer, pid|
        writer.winsize = [24, 80]
        begin
          loop do
            raise "child timeout" unless IO.select([reader], nil, nil, 10)
            output << reader.readpartial(4096)
          end
        rescue EOFError, Errno::EIO
          Process.wait(pid)
        end
      end
      match = output.match(/RESULT:(\d+)\|([^|\r\n]+)\|([^\r\n]+)/)
      expect(match).not_to be_nil, "missing RESULT line in #{output.inspect}"
      expect(match[1].to_i).to eq(code)
      expect(settled(match[3])).to eq(settled(match[2]))
      expect(output).to include("\e[?25h", "\e[<u", "\e[?1049l", "\e[?2004l", "\e[<u\e[0m\e[?1049l")
    end
  end
end
