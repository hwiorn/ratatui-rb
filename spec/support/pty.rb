# frozen_string_literal: true

require "io/console"
require "pty" unless Gem.win_platform?
require "rbconfig"
require "tempfile"

# Runs Ruby against the real extension in a child whose controlling terminal is a
# PTY, and plays the terminal emulator on the other end.
module PtyHelpers
  LIB = File.expand_path("../../lib", __dir__)
  TIMEOUT = 30
  # What crossterm writes to ask whether the extended key protocol is supported.
  KEYBOARD_QUERY = "\e[?u\e[c"
  # A supporting terminal reports its flags before its device attributes, an
  # unsupporting one sends only the attributes, and a silent one sends nothing.
  KEYBOARD_ANSWERS = { supported: "\e[?0u\e[?62c", unsupported: "\e[?62c", silent: "" }.freeze
  READY = "PTY-READY"

  # Everything the script wrote to the terminal.
  def pty_run(script, keyboard: :supported, status: 0)
    pty_session(script, keyboard: keyboard, status: status)
  end

  # The value of the script's last expression.
  def pty_eval(script, keyboard: :supported, input: nil)
    Tempfile.create("pty-result") do |file|
      wrapped = "File.binwrite(#{file.path.inspect}, Marshal.dump(begin\n#{script}\nend))"
      pty_session(wrapped, keyboard: keyboard, input: input)
      Marshal.load(File.binread(file.path))
    end
  end

  # The events Ratatui::Events.read returns after the terminal sends `input`.
  def pty_events(input)
    pty_eval(<<~RUBY, input: input)
      terminal = Ratatui::Terminal.new
      terminal.enable_bracketed_paste
      $stdout.write(#{READY.inspect})
      $stdout.flush
      events = []
      events << Ratatui::Events.read while Ratatui::Events.poll(events.empty? ? 5000 : 200)
      terminal.close
      events
    RUBY
  end

  private

  # `input` is typed once the script has written READY.
  def pty_session(script, keyboard:, input: nil, status: 0)
    reader, writer, pid = PTY.spawn(RbConfig.ruby, "-I", LIB, "-r", "ratatui", "-e", script)
    reader.winsize = [24, 80]
    output = pty_converse(reader, writer, KEYBOARD_ANSWERS.fetch(keyboard), input)
    _, result = Process.wait2(pid)
    pid = nil
    return output if result.exitstatus == status

    raise "PTY child ended with #{result.inspect}, expected exit #{status}: #{output.inspect}"
  ensure
    if pid
      Process.kill(:KILL, pid)
      Process.wait(pid)
    end
    reader&.close
    writer&.close
  end

  def pty_converse(reader, writer, answer, input)
    output = "".b
    pending = "".b
    answered = 0
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + TIMEOUT
    loop do
      if Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline
        raise "PTY child still running after #{TIMEOUT}s: #{output.inspect}"
      end

      readable, writable = IO.select([reader], pending.empty? ? [] : [writer], [], 1)
      pending = pty_write(writer, pending) if writable&.any?
      next unless readable&.any?

      chunk = pty_read(reader)
      return output unless chunk

      output << chunk
      asked = output.scan(KEYBOARD_QUERY).size
      pending << answer * (asked - answered)
      answered = asked
      if input && output.include?(READY)
        pending << input.b
        input = nil
      end
    end
  end

  def pty_write(writer, pending)
    written = writer.write_nonblock(pending, exception: false)
    written == :wait_writable ? pending : pending.byteslice(written..)
  end

  def pty_read(reader)
    reader.readpartial(65_536)
  rescue EOFError, Errno::EIO # the child closed its end: EIO on Linux, EOF elsewhere
    nil
  end
end

RSpec.configure { |config| config.include PtyHelpers }
