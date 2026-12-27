# frozen_string_literal: true

require_relative "pty"
require "io/console"
require "pty"
require "rbconfig"
require "tmpdir"

# One child per case with optional extended keys and mouse capture, and bracketed
# paste enabled. Each input part is written only after the child announces that
# it waits for it.
class InputPtyDriver
  CHILD = <<~'RUBY'
    count, path = Integer(ARGV[0]), ARGV[1]
    terminal = Ratatui::Terminal.new
    terminal.enable_bracketed_paste
    enhanced = ARGV[2] == "true"
    if enhanced
      terminal.enable_mouse
      abort "keyboard enhancement was not negotiated" unless terminal.enable_keyboard_enhancement
    end
    sentinel = { type: :key, key: "!", modifiers: [], kind: :press }
    quiet = Integer(ARGV[3]) if ARGV[3] && !ARGV[3].empty?
    results = count.times.map do |index|
      $stdout.write("<PART #{index}>")
      $stdout.flush
      events = []
      wait_ms = quiet || (index == count - 1 ? (enhanced ? 2000 : 1000) : 200)
      if IO.select([$stdin], nil, nil, 10)
        while events.size < 64 && Ratatui::Events.poll(wait_ms)
          events << Ratatui::Events.read
          break if events.last == sentinel
        end
      end
      events
    end
    File.binwrite(path, Marshal.dump(results))
    terminal.close
  RUBY

  def initialize(enhanced: false, quiet: nil)
    @enhanced = enhanced
    @quiet = quiet
  end

  # The events delivered for each part, for every labelled list of parts.
  def run_all(cases)
    queue = Queue.new
    cases.each { |entry| queue << entry }
    queue.close
    workers = Array.new(8) do
      Thread.new do
        done = []
        while (label, parts = queue.pop)
          done << [label, run(parts)]
        end
        done
      end
    end
    workers.flat_map(&:value).to_h
  end

  def run(parts)
    Dir.mktmpdir do |home|
      path = File.join(home, "events")
      reader, writer, pid = PTY.spawn({ "HOME" => home }, RbConfig.ruby, "-I", PtyHelpers::LIB,
                                      "-r", "ratatui", "-e", CHILD, parts.size.to_s, path, @enhanced.to_s, @quiet.to_s)
      begin
        reader.winsize = [24, 80]
        output = converse(reader, writer, parts)
        status = Process.wait2(pid).last
        pid = nil
        raise "PTY child failed with #{status}: #{output.inspect}" unless status.success?

        Marshal.load(File.binread(path))
      ensure
        if pid
          Process.kill(:KILL, pid)
          Process.wait(pid)
        end
        reader.close
        writer.close
      end
    end
  end

  def converse(reader, writer, parts)
    output = +"".b
    pending = +"".b
    offset = 0
    sent = 0
    answered = false
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 30
    loop do
      if @enhanced && !answered && output.include?(PtyHelpers::KEYBOARD_QUERY)
        pending << PtyHelpers::KEYBOARD_ANSWERS.fetch(:supported)
        answered = true
      end
      if sent < parts.size && output.include?("<PART #{sent}>")
        pending << parts[sent].b
        sent += 1
      end
      left = deadline - Process.clock_gettime(Process::CLOCK_MONOTONIC)
      raise "PTY child timed out: #{output.byteslice([output.bytesize - 200, 0].max, 200).inspect}" unless left.positive?

      readable, writable = IO.select([reader], pending.empty? ? [] : [writer], nil, left)
      if writable&.any?
        begin
          written = writer.write_nonblock(pending.byteslice(offset, 16_384), exception: false)
        rescue Errno::EIO
          return output
        end
        next if written == :wait_writable

        offset += written
        if offset == pending.bytesize
          pending.clear
          offset = 0
        end
      end
      next unless readable&.any?

      begin
        output << reader.readpartial(4096)
      rescue EOFError, Errno::EIO
        return output
      end
    end
  end
end
