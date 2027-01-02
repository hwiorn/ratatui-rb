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
  # A device attributes query on its own, which every terminal that answers does.
  ATTRIBUTES_QUERY = /(?<!\?u)\e\[c/
  ATTRIBUTES = "\e[?62c"
  # What ends the switching off of mouse reporting.
  MOUSE_OFF = "\e[?1000l"
  CURSOR_QUERY = "\e[6n".b
  CURSOR_ANSWER = "\e[1;1R".b
  READY = "PTY-READY"
  # Seconds between the parts of an `input` given as an Array.
  PAUSE = 1

  # macOS sets PENDIN, 0x20000000 of lflag, by itself when input is pending at a
  # switch back to cooked mode: a state of the line discipline, not a setting.
  # Takes `stty -g` output; other systems have no `lflag=` in it.
  def settled(settings)
    settings.sub(/(?<=:lflag=)\h+/) { |lflag| (lflag.to_i(16) & ~0x20000000).to_s(16) }
  end

  # Everything the script wrote to the terminal.
  def pty_run(script, keyboard: :supported, status: 0)
    pty_session(script, keyboard: keyboard, status: status)
  end

  # The value of the script's last expression.
  # `late` is what is still on its way from the terminal when the mouse is switched
  # off: it arrives then, ahead of any later answer.
  def pty_eval(script, keyboard: :supported, input: nil, resize: nil, late: nil)
    Tempfile.create("pty-result") do |file|
      wrapped = "File.binwrite(#{file.path.inspect}, Marshal.dump(begin\n#{script}\nend))"
      pty_session(wrapped, keyboard: keyboard, input: input, resize: resize, late: late)
      Marshal.load(File.binread(file.path))
    end
  end

  # The events Ratatui::Events.read returns after the terminal sends `input`.
  # With `keyboard`, the script also asks a terminal that answers that way for the
  # extended key protocol.
  def pty_events(input, keyboard: nil)
    pty_eval(<<~RUBY, keyboard: keyboard || :supported, input: input)
      terminal = Ratatui::Terminal.new
      terminal.enable_bracketed_paste
      #{"terminal.enable_keyboard_enhancement" if keyboard}
      $stdout.write(#{READY.inspect})
      $stdout.flush
      events = []
      events << Ratatui::Events.read while Ratatui::Events.poll(events.empty? ? 5000 : 200)
      terminal.close
      events
    RUBY
  end

  private

  # Once the script has written READY, `input` is typed, an Array one part at a
  # time, and the window takes the [rows, columns] of `resize`.
  def pty_session(script, keyboard:, input: nil, resize: nil, status: 0, late: nil)
    reader, writer, pid = PTY.spawn(RbConfig.ruby, "-I", LIB, "-r", "ratatui", "-e", script)
    reader.winsize = [24, 80]
    attributes = keyboard == :silent ? "" : ATTRIBUTES
    output = pty_converse(reader, writer, KEYBOARD_ANSWERS.fetch(keyboard), attributes, late, input, resize)
    _, result = Process.wait2(pid)
    pid = nil
    return output if result.exitstatus == status

    raise "PTY child ended with #{result.inspect}, expected exit #{status}: #{output.inspect}"
  ensure
    if pid
      # The child leads its session, so its group holds what it forked as well.
      Process.kill(:KILL, -pid)
      Process.wait(pid)
    end
    reader&.close
    writer&.close
  end

  def pty_converse(reader, writer, answer, attributes, late, input, resize)
    output = "".b
    pending = "".b
    parts = Array(input).map(&:b)
    part_due = 0
    answered = 0
    identified = 0
    switched_off = 0
    located = 0
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + TIMEOUT
    loop do
      now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      raise "PTY child still running after #{TIMEOUT}s: #{output.inspect}" if now > deadline

      if parts.any? && now >= part_due && output.include?(READY)
        pending << parts.shift
        part_due = now + PAUSE
      end
      readable, writable = IO.select([reader], pending.empty? ? [] : [writer], [], parts.empty? ? 1 : 0.05)
      pending = pty_write(writer, pending) if writable&.any?
      next unless readable&.any?

      chunk = pty_read(reader)
      return output unless chunk

      output << chunk
      asked = output.scan(KEYBOARD_QUERY).size
      pending << answer * (asked - answered)
      answered = asked
      off = output.scan(MOUSE_OFF).size
      pending << late.to_s.b * (off - switched_off)
      switched_off = off
      queried = output.scan(ATTRIBUTES_QUERY).size
      pending << attributes.b * (queried - identified)
      identified = queried
      placed = output.scan(CURSOR_QUERY).size
      pending << CURSOR_ANSWER * (placed - located)
      located = placed
      if resize && output.include?(READY)
        reader.winsize = resize
        resize = nil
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
