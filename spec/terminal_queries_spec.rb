# frozen_string_literal: true

require "spec_helper"
require "tmpdir"
require_relative "support/pty"

# REQ-INPUT-3: a keyboard capability query overlapping user input ends on time,
# keeps the arrival order and leaves a standalone Esc alone.
RSpec.describe "Ratatui::Events terminal queries", skip: (Gem.win_platform? && "needs a Unix PTY") do
  # Seconds the parent gives one child, from spawn to exit.
  let(:child_deadline) { 8 }
  # The query has one deadline of two seconds; the rest is scheduling margin.
  let(:query_bound) { 3.0 }

  def key_event(key, *modifiers, kind: :press)
    { type: :key, key: key, modifiers: modifiers, kind: kind }
  end

  def keys(text) = text.each_char.map { |char| key_event(char) }

  def paste_event(text) = { type: :paste, text: text }

  def pasted(text) = "\e[200~#{text}\e[201~"

  def now = Process.clock_gettime(Process::CLOCK_MONOTONIC)

  # The child probes, writes PTY-READY and reads nothing until the gate exists,
  # so all of `typed` is waiting in the tty buffer at its first read.
  def child_script(gate, result, preload, redirected)
    <<~RUBY
      def now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      before = `stty -g`
      terminal = Ratatui::Terminal.new
      terminal.enable_bracketed_paste
      if #{preload}
        $stdout.write("PTY-PRELOAD")
        $stdout.flush
        abort "missing preload" unless IO.select([$stdin], nil, nil, 3)
      end
      started = now
      original = $stdout.dup if #{redirected}
      $stdout.reopen(File::NULL, "w") if original
      supported = terminal.enable_keyboard_enhancement
      if original
        $stdout.reopen(original)
        original.close
      end
      elapsed = now - started
      $stdout.write("PTY-READY")
      $stdout.flush
      sleep 0.01 until File.exist?(#{gate.inspect})
      events = []
      events << Ratatui::Events.read while Ratatui::Events.poll(500)
      $stdout.write("PTY-DRAINED")
      $stdout.flush
      events << Ratatui::Events.read while Ratatui::Events.poll(1000)
      terminal.close
      File.binwrite(#{result.inspect}, Marshal.dump(
        supported: supported, elapsed: elapsed, events: events, before: before, after: `stty -g`
      ))
    RUBY
  end

  # Reads the child's output until it holds `marker`, or until EOF without one.
  # False when the deadline passes first, or the child ends without the marker.
  def read_until(reader, output, marker, deadline)
    until marker && output.include?(marker)
      remaining = deadline - now
      return false unless remaining.positive? && IO.select([reader], nil, nil, remaining)

      begin
        output << reader.readpartial(65_536)
      rescue EOFError, Errno::EIO # the child closed its end
        return marker.nil?
      end
    end
    true
  end

  # Writes `bytes` without blocking on a full PTY buffer (macOS buffers ~1 KiB),
  # draining `reader` at the same time so parent and child never deadlock.
  def write_all(reader, writer, output, bytes, deadline, gate: nil, open_on_full: false)
    data = bytes.b
    offset = 0
    released = false
    while offset < data.bytesize
      if gate && !released && !open_on_full && output.include?("PTY-READY")
        File.write(gate, "")
        released = true
      end
      remaining = deadline - now
      return false unless remaining.positive?

      readable, writable = IO.select([reader], [writer], nil, open_on_full && !released ? [remaining, 0.05].min : remaining)
      if open_on_full && !released && writable.nil?
        File.write(gate, "")
        released = true
        next
      end
      return false unless readable || writable

      if writable&.any?
        written = writer.write_nonblock(data.byteslice(offset, 1024), exception: false)
        if written == :wait_writable
          if open_on_full && !released
            File.write(gate, "")
            released = true
          end
        elsif written.is_a?(Integer)
          offset += written
        end
      end
      next unless readable&.any?

      begin
        output << reader.readpartial(65_536)
      rescue EOFError, Errno::EIO
        return false
      end
    end
    true
  end

  # Plays the terminal for one child. `reply` is a list of [seconds, bytes]
  # written once the query arrives, `typed` is sent after the probe returned and
  # `later` after the child has drained everything before it.
  def converse(reader, writer, gate, reply:, typed:, later:, preload:)
    output = "".b
    deadline = now + child_deadline
    unless preload.empty?
      raise "preload timeout" unless read_until(reader, output, "PTY-PRELOAD", deadline)

      Array(preload).each_with_index do |chunk, index|
        sleep 0.1 if index.positive?
        return [false, output] unless write_all(reader, writer, output, chunk, deadline)
      end
    end
    finished = (reply.nil? || read_until(reader, output, PtyHelpers::KEYBOARD_QUERY, deadline)) && begin
      ok = true
      Array(reply).each do |pause, bytes|
        sleep pause
        unless write_all(reader, writer, output, bytes, deadline, gate: gate)
          ok = false
          break
        end
      end
      ok && read_until(reader, output, "PTY-READY", deadline)
    end
    finished &&= begin
      write_all(reader, writer, output, typed, deadline, gate: gate, open_on_full: true) && begin
        File.write(gate, "") unless File.exist?(gate)
        read_until(reader, output, "PTY-DRAINED", deadline)
      end
    end
    finished &&= write_all(reader, writer, output, later, deadline) && read_until(reader, output, nil, deadline)
    [finished, output]
  end

  # What one child saw. A child still running at the deadline is killed and
  # reported as `finished: false`; only that child's own pid is signalled.
  def probe(reply:, typed: "", later: "", preload: "", redirected: false)
    Dir.mktmpdir("pty-query") do |home|
      gate = File.join(home, "gate")
      result = File.join(home, "result")
      reader, writer, pid = PTY.spawn(
        { "HOME" => home }, RbConfig.ruby, "-I", PtyHelpers::LIB, "-r", "ratatui", "-e", child_script(gate, result, !preload.empty?, redirected)
      )
      begin
        reader.winsize = [24, 80]
        finished, output = converse(reader, writer, gate, reply: reply, typed: typed, later: later, preload: preload)
        next { finished: false, output: output } unless finished

        _, status = Process.wait2(pid)
        pid = nil
        raise "PTY child ended with #{status.inspect}: #{output.inspect}" unless status.success?

        { finished: true, output: output, **Marshal.load(File.binread(result)) }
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

  # The probe returned in time, answered `supported`, left these events in this
  # order and put the terminal back.
  def expect_probe(label, outcome, supported:, events:)
    expect([label, outcome[:finished]]).to eq([label, true])
    return unless outcome[:finished]

    expect([label, outcome[:supported], outcome[:events]]).to eq([label, supported, events])
    expect([label, outcome[:elapsed]]).to match([label, be < query_bound])
    expect([label, outcome[:output].include?("\e[>3u"), outcome[:output].include?("\e[<1u")])
      .to eq([label, supported, supported])
    expect([label, settled(outcome[:after])]).to eq([label, settled(outcome[:before])])
  end

  # allium:native-ordered-input-query
  it "returns waiting keys in order around a keyboard query", :aggregate_failures do
    [
      ["broken attributes", [[0, "\e[?;;c\e[?0u\e[?62c"]], true, ""],
      ["keys around flags and attributes", [[0, "a\e[?0ub\e[?62cc"]], true, "abc"],
      ["reply split inside the flags", [[0, "a\e[?0"], [0.05, "ub\e[?62cc"]], true, "abc"],
      ["keys around attributes only", [[0, "a\e[?62cb"]], false, "ab"],
      ["keys with no reply", [[0, "ab"]], false, "ab"]
    ].each do |label, reply, supported, waiting|
      outcome = probe(reply: reply, typed: "k!|")
      expect_probe(label, outcome, supported: supported, events: keys("#{waiting}k!|"))
    end
  end

  # allium:native-ordered-input-query
  it "ignores stale flags behind a waiting key" do
    outcome = probe(preload: "a\e[?0u", reply: [[0, "\e[?62c"]], typed: "b")
    expect_probe("stale", outcome, supported: false, events: keys("ab"))
  end

  # allium:bounded-query
  it "stops probing under input pressure without swallowing user keys" do
    text = "ab" * 4096
    outcome = probe(reply: [[0, "#{text}\e[?0u\e[?62c"]], typed: "!")
    expect(outcome[:finished]).to be(true)
    expect(outcome[:supported]).to be(false)
    expect(outcome[:events]).to eq(keys(text + "!"))
    expect(outcome[:elapsed]).to be < query_bound
  end

  it "sends capability queries to the controlling tty even when stdout is redirected" do
    outcome = probe(reply: [[0, "\e[?62c"]], typed: "k", redirected: true)
    expect_probe("redirected", outcome, supported: false, events: keys("k"))
  end

  # allium:bounded-replies
  it "drains stale replies after a preloaded paste across three reads" do
    body = "a" * 3072
    outcome = probe(preload: "#{pasted(body)}\e[?0u", reply: [[0, "\e[?62c"]], typed: "!")
    expect(outcome[:finished]).to be(true)
    expect(outcome[:supported]).to be(false)
    expect(outcome[:events]).to eq([paste_event(body), key_event("!")])
  end

  it "lets a split UTF-8 scalar finish before issuing the query" do
    outcome = probe(preload: ["\xED".b, "\x95\x9C".b], reply: [[0, "\e[?0u\e[?62c"]], typed: "!")
    expect_probe("partial scalar", outcome, supported: true, events: keys("한!"))
  end

  # allium:bounded-query
  it "does not block when output stops between the reply and the keyboard push",
     skip: !RUBY_PLATFORM.include?("linux") do
    Dir.mktmpdir("keyboard-flow") do |home|
      result = File.join(home, "answer")
      body = <<~RUBY
        t = Ratatui::Terminal.new
        File.write(#{result.inspect}, t.enable_keyboard_enhancement.to_s)
        t.close
      RUBY
      reader, writer, pid = PTY.spawn(RbConfig.ruby, "-I", PtyHelpers::LIB, "-rratatui", "-e", body)
      begin
        writer.winsize = [24, 80]
        output = +"".b
        expect(read_until(reader, output, PtyHelpers::KEYBOARD_QUERY, now + child_deadline)).to be(true)
        File.open("/proc/#{pid}/fd/1", "w") do |tty|
          tty.ioctl(0x540A, 0) # Linux TCXONC, TCOOFF
          begin
            writer.write("\e[?0u\e[?62c")
            deadline = now + query_bound
            sleep 0.01 until File.size?(result) || now >= deadline
            expect(File.size?(result)).to be_truthy
            expect(File.read(result)).to eq("false")
          ensure
            tty.ioctl(0x540A, 1) # TCOON
          end
        end
        expect(read_until(reader, output, nil, now + child_deadline)).to be(true)
        _, status = Process.wait2(pid)
        pid = nil
        expect(status).to be_success
        expect(output).not_to include("\e[>3u", "\e[<1u")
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

  it "never injects a query inside an unfinished paste" do
    outcome = probe(preload: "\e[200~abc", reply: nil, typed: "def\e[201~!")
    expect(outcome[:finished]).to be(true)
    expect(outcome[:output]).not_to include(PtyHelpers::KEYBOARD_QUERY)
    expect(outcome[:events]).to eq([paste_event("abcdef"), key_event("!")])
  end

  it "pushes and pops keyboard flags on the queried tty when stdout is redirected" do
    outcome = probe(reply: [[0, "\e[?0u\e[?62c"]], typed: "!", redirected: true)
    expect_probe("redirected flags", outcome, supported: true, events: keys("!"))
  end

  it "queries the stdin PTY even without a controlling terminal" do
    success = pty_eval(<<~'RUBY')
      pid = fork do
        Process.setsid
        terminal = Ratatui::Terminal.new
        supported = terminal.enable_keyboard_enhancement
        terminal.close
        exit!(supported ? 0 : 1)
      end
      Process.wait2(pid).last.success?
    RUBY
    expect(success).to be(true)
  end

  it "keeps standalone Esc at read boundaries", :aggregate_failures do
    text = "a" * 1011
    full = pasted(text)
    bare = "a" * 1023
    # Both put the Esc at byte 1024, the last one of a full tty buffer.
    expect([full.bytesize, bare.bytesize]).to eq([1023, 1023])
    paste = paste_event(text)
    esc = key_event(:esc)
    z = key_event("z")

    [
      ["paste then Esc, later key", "#{full}\e", "z", [paste, esc, z]],
      ["keys then Esc, later key", "#{bare}\e", "z", keys(bare) + [esc, z]],
      ["repeated Esc ending the buffer", "#{pasted("a" * 1010)}\e\e", "z", [paste_event("a" * 1010), esc, esc, z]],
      ["Alt spanning the boundary", "#{full}\ea", "", [paste, key_event("a", :alt)]],
      ["paste header spanning the boundary", "#{full}#{pasted("b")}", "", [paste, paste_event("b")]],
      ["same-read Alt letter", "\ea", "", [key_event("a", :alt)]],
      ["same-read Alt slash", "\e/", "", [key_event("/", :alt)]],
      ["same-read repeated Esc", "\e\e", "", [esc, esc]],
      ["same-read Esc then CSI arrow", "\e\e[A", "", [esc, key_event(:up)]],
      ["same-read Esc then SS3 arrow", "\e\eOA", "", [esc, key_event(:up)]]
    ].each do |label, typed, later, events|
      outcome = probe(reply: [[0, "\e[?62c"]], typed: typed, later: later)
      expect_probe(label, outcome, supported: false, events: events)
    end
  end

  # allium:native-ordered-input-query
  it "returns when a keyboard reply is incomplete", :aggregate_failures do
    # Flags alone may or may not count as support, so only the return, its bound
    # and the following key are required. A late reply must not restart the wait.
    [["flags without attributes", 0], ["late flags without attributes", 1.5]].each do |label, pause|
      outcome = probe(reply: [[pause, "\e[?0u"]], typed: "k")
      expect([label, outcome[:finished]]).to eq([label, true])
      next unless outcome[:finished]

      expect_probe(label, outcome, supported: outcome[:supported] == true, events: keys("k"))
    end

    [
      ["no reply", [], "k"],
      # "x" is a final byte (ECMA-48 5.4), so the "u" after it is typed input.
      ["flags cut short by a final byte", [[0, "\e[?xu\e[?62c"]], "uk"],
      ["flags with a colon and 0x3C", [[0, "\e[?1:<u\e[?62c"]], "k"],
      ["negative flags", [[0, "\e[?-1u\e[?62c"]], "k"],
      ["overflowing flags", [[0, "\e[?99999999999999999999u\e[?62c"]], "k"],
      ["an unrelated report", [[0, "\e[5;10R\e[?62c"]], "k"]
    ].each do |label, reply, waiting|
      expect_probe(label, probe(reply: reply, typed: "k"), supported: false, events: keys(waiting))
    end
  end
end
