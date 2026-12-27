# frozen_string_literal: true

require "spec_helper"
require "objspace"
require_relative "support/pty"

RSpec.describe "terminal allocation limits" do
  let(:large) { Ratatui::Rect.new(0, 0, 1025, 1024) }

  # allium:grid-storage
  it "reports and refreshes native storage for buffers, terminal grids and snapshots" do
    area = Ratatui::Rect.new(0, 0, 128, 96)
    minimum = area.width * area.height * 16
    buffer = Ratatui::Buffer.empty(Ratatui::Rect.new(0, 0, 2, 1))
    expect(ObjectSpace.memsize_of(buffer)).to be < minimum
    buffer.resize(area)
    expect(ObjectSpace.memsize_of(buffer)).to be >= minimum
    terminal = Ratatui::Terminal.test(area.width, area.height)
    terminal.draw { expect(ObjectSpace.memsize_of(terminal)).to be >= minimum * 3 }
    expect(ObjectSpace.memsize_of(terminal.buffer)).to be >= minimum
  end

  it "accounts for long graphemes in a displayed frame and releases their charge on overwrite" do
    terminal = Ratatui::Terminal.test(2, 1)
    before = ObjectSpace.memsize_of(terminal)
    text = "a" + "\u0301" * 32_768
    terminal.draw { |frame| frame.render_full(text) }
    expect(terminal.cell(0, 0).symbol).to eq(text)
    expect(ObjectSpace.memsize_of(terminal)).to be >= before + 2 * text.bytesize
    reported = ObjectSpace.memsize_of(terminal)
    expect(ObjectSpace.memsize_of(terminal.buffer)).to be >= text.bytesize
    terminal.draw { |frame| frame.render_full(text) }
    expect(ObjectSpace.memsize_of(terminal)).to eq(reported)
    terminal.clear
    expect(ObjectSpace.memsize_of(terminal)).to eq(before)
    terminal.draw { |frame| frame.render_full(text) }
    terminal.draw { |frame| frame.render_full("ok") }
    expect(ObjectSpace.memsize_of(terminal)).to eq(before)
  end

  it "tracks long cell symbols when cloned, overwritten or reset" do
    symbol = "x" * 65_536
    cell = Ratatui::Cell.new(symbol)
    expect(ObjectSpace.memsize_of(cell)).to be >= symbol.bytesize
    buffer = Ratatui::Buffer.filled(Ratatui::Rect.new(0, 0, 2, 1), cell)
    expect(ObjectSpace.memsize_of(buffer)).to be >= symbol.bytesize * 2
    expect(ObjectSpace.memsize_of(buffer.cell(1, 0))).to be >= symbol.bytesize
    buffer.set_cell(0, 0, Ratatui::Cell.new("x"))
    expect(ObjectSpace.memsize_of(buffer)).to be_between(symbol.bytesize, symbol.bytesize * 2 - 1)
    buffer.set_string(1, 0, "y", Ratatui::Style.new)
    expect(ObjectSpace.memsize_of(buffer)).to be < symbol.bytesize
    buffer.set_cell(1, 0, cell)
    expect(ObjectSpace.memsize_of(buffer)).to be >= symbol.bytesize
    buffer.reset
    expect(ObjectSpace.memsize_of(buffer)).to be < symbol.bytesize
  end

  # allium:safe-buffer-write
  it "rejects invalid string coordinates without indexing outside a non-zero-origin area" do
    buffer = Ratatui::Buffer.empty(Ratatui::Rect.new(3, 4, 2, 1))
    style = Ratatui::Style.new
    [[2, 4], [5, 4], [3, 3], [3, 5]].each do |x, y|
      expect { buffer.set_string(x, y, "x", style) }.to raise_error(ArgumentError, /outside/)
    end
    buffer.set_string(3, 4, "ok", style)
    expect(buffer.lines).to eq(["ok"])
  end

  # allium:bounded-grid
  it "bounds new grids and keeps an existing buffer intact if resize fails" do
    expect { Ratatui::Buffer.empty(large) }.to raise_error(RangeError, /cells/)
    expect { Ratatui::Terminal.test(large.width, large.height) }.to raise_error(RangeError, /cells/)
    area = Ratatui::Rect.new(0, 0, 2, 1)
    buffer = Ratatui::Buffer.filled(area, Ratatui::Cell.new("가"))
    expect { buffer.resize(large) }.to raise_error(RangeError, /cells/)
    expect(buffer.area).to eq(area)
    expect(buffer.cell(0, 0).symbol).to eq("가")
  end

  it "checks repeated symbol bytes before cloning a filled cell" do
    area = Ratatui::Rect.new(0, 0, 128, 128)
    symbol = Ratatui::Cell.new("x" * 4097)
    expect { Ratatui::Buffer.filled(area, symbol) }.to raise_error(RangeError, /symbol/)
  end

  it "can draw again after an oversized PTY is resized back", skip: Gem.win_platform? do
    result = pty_eval(<<~'RUBY')
      require "io/console"
      before = `stty -g`
      $stdout.winsize = [1025, 1024]
      begin
        Ratatui::Terminal.new.close
        rejected = false
      rescue RuntimeError => e
        rejected = e.message.include?("cells")
      end
      after_first = `stty -g`
      $stdout.winsize = [24, 80]
      terminal = Ratatui::Terminal.new
      $stdout.winsize = [1025, 1024]
      begin
        terminal.draw(synchronized: true) { |_| }
        redraw = false
      rescue RuntimeError => e
        redraw = e.message.include?("cells")
      end
      $stdout.winsize = [24, 80]
      terminal.draw { |frame| frame.render_full("복구") }
      terminal.close
      [rejected, before, after_first, redraw, `stty -g`]
    RUBY
    rejected, before, after_first, redraw, after_second = result
    expect([rejected, settled(after_first) == settled(before), redraw, settled(after_second) == settled(before)])
      .to eq([true, true, true, true])
  end

  # allium:free-disconnected-grids
  it "releases the screen grids if cursor recovery fails on collection",
     skip: !File.exist?("/dev/full") || !File.exist?("/proc/self/status") do
    growth = pty_eval(<<~'RUBY')
      require "io/console"
      $stdout.winsize = [160, 160]
      $stderr.reopen(File::NULL, "w")
      tty = $stdout.dup
      rss = -> { File.read("/proc/self/status")[/^VmRSS:\s+(\d+)/, 1].to_i }
      drop = lambda do
        terminal = Ratatui::Terminal.new
        terminal.hide_cursor
        $stdout.reopen("/dev/full", "w")
        terminal = nil
        GC.start
        $stdout.reopen(tty)
      end
      3.times { drop.call }
      before = rss.call
      16.times { drop.call }
      rss.call - before
    RUBY
    # Leaking both 160x160 grids every time retained over 30 MiB.
    expect(growth).to be < 16 * 1024
  end

  # allium:bounded-initialization
  it "leaves raw mode after the alternate screen write fails", skip: !File.exist?("/dev/full") do
    result = pty_eval(<<~'RUBY')
      before = `stty -g`
      original = $stdout.dup
      $stdout.reopen("/dev/full", "w")
      begin
        Ratatui::Terminal.new
        failed = false
      rescue RuntimeError
        failed = true
      ensure
        $stdout.reopen(original)
        original.close
      end
      [failed, before == `stty -g`]
    RUBY
    expect(result).to eq([true, true])
  end
end
