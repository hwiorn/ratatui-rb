# frozen_string_literal: true

require "spec_helper"
require "open3"
require "rbconfig"
require_relative "support/pty"

# REQ-RTUI-6: inside a draw block, cells already drawn can be read and given
# another style, and nothing else about them changes.
RSpec.describe "Ratatui::Frame cells" do
  let(:red) { Ratatui::Color.named(:red) }
  let(:blue) { Ratatui::Color.named(:blue) }
  let(:red_text) { Ratatui::Style.new.fg(:red) }
  let(:terminal) { Ratatui::Terminal.test(10, 2) }

  def paragraph(text, style: Ratatui::Style.new)
    Ratatui::Widgets::Paragraph.new(text).style(style)
  end

  # Draws `text` and hands the frame to the block while it is still valid.
  def drawing(text, style: Ratatui::Style.new)
    terminal.draw do |frame|
      frame.render_widget(paragraph(text, style: style), frame.area)
      yield frame
    end
  end

  it "reads the cell a widget has just drawn" do
    read = nil
    drawing("abc", style: Ratatui::Style.new.bg(:blue)) { |frame| read = frame.cell(1, 0) }
    expect(read).to be_a(Ratatui::Cell)
    expect([read.symbol, read.style.bg]).to eq(["b", blue])
  end

  it "shows the new colour on the final screen and keeps the character" do
    drawing("abc") { |frame| frame.set_cell_style(1, 0, red_text) }
    expect([terminal.cell(1, 0).symbol, terminal.cell(1, 0).style.fg]).to eq(["b", red])
    expect([terminal.cell(0, 0).style.fg, terminal.cell(2, 0).style.fg]).not_to include(red)
    expect(terminal.line(0)).to start_with("abc")
  end

  it "changes only what the style sets" do
    drawing("abc", style: Ratatui::Style.new.bg(:blue)) do |frame|
      frame.set_cell_style(1, 0, red_text)
      expect([frame.cell(1, 0).style.fg, frame.cell(1, 0).style.bg]).to eq([red, blue])
    end
    expect([terminal.cell(1, 0).style.fg, terminal.cell(1, 0).style.bg]).to eq([red, blue])
  end

  it "reads and restyles the cell at 0,0" do
    read = nil
    drawing("abc") do |frame|
      read = frame.cell(0, 0).symbol
      frame.set_cell_style(0, 0, red_text)
    end
    expect([read, terminal.cell(0, 0).symbol, terminal.cell(0, 0).style.fg]).to eq(["a", "a", red])
  end

  # A terminal takes the colour of a two column character from its first cell, so
  # that cell has to change for the new colour to be seen.
  it "restyles the whole wide character from its second half" do
    drawing("한a") do |frame|
      expect([frame.cell(0, 0).symbol, frame.cell(1, 0).symbol]).to eq(["한", " "])
      frame.set_cell_style(1, 0, red_text)
      expect([frame.cell(0, 0).style.fg, frame.cell(1, 0).style.fg]).to eq([red, red])
    end
    # The second cell is never sent to the screen, so only the first can show it.
    expect(terminal.cell(0, 0).style.fg).to eq(red)
    expect(terminal.cell(2, 0).style.fg).not_to eq(red)
    expect([terminal.cell(0, 0).symbol, terminal.line(0)]).to eq(["한", "한 a       "])
  end

  it "reads nil and refuses to write outside the area" do
    drawing("abc") do |frame|
      [[10, 0], [0, 2], [65_535, 65_535], [-1, 0], [0, -1]].each do |x, y|
        expect(frame.cell(x, y)).to be_nil, "cell(#{x}, #{y})"
        expect { frame.set_cell_style(x, y, red_text) }.to raise_error(ArgumentError, /outside/)
      end
    end
    cells = (0...10).to_a.product([0, 1]).map { |column, row| terminal.cell(column, row) }
    expect(cells.map { |cell| cell.style.fg }).not_to include(red)
    expect(terminal.lines).to eq(["abc       ", "          "])
  end

  it "rejects a style that is not a Ratatui::Style" do
    drawing("abc") do |frame|
      expect { frame.set_cell_style(0, 0, :red) }.to raise_error(TypeError, "expected a Ratatui::Style")
    end
  end

  def expect_outside_draw(frame)
    message = "Ratatui::Frame used outside of its draw block"
    expect { frame.cell(0, 0) }.to raise_error(RuntimeError, message)
    expect { frame.set_cell_style(0, 0, red_text) }.to raise_error(RuntimeError, message)
  end

  it "raises RuntimeError for a frame used after its draw block" do
    escaped = nil
    drawing("abc") { |frame| escaped = frame }
    expect_outside_draw(escaped)
    drawing("def") { expect_outside_draw(escaped) }
    expect(terminal.cell(0, 0).style.fg).not_to eq(red)
  end

  it "raises RuntimeError for a frame whose draw block raised" do
    escaped = nil
    expect { drawing("abc") { |frame| (escaped = frame) && raise("boom") } }.to raise_error("boom")
    expect_outside_draw(escaped)
  end

  it "changes 80 cells of a 120x40 screen within 1 ms", :native_speed do
    screen = Ratatui::Terminal.test(120, 40)
    style = red_text
    seconds = Array.new(21) do
      spent = nil
      screen.draw do |frame|
        started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
        80.times { |x| frame.set_cell_style(x, 20, style) }
        spent = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
      end
      spent
    end
    expect(seconds.sort[10]).to be <= 0.001
    expect([screen.cell(0, 20).style.fg, screen.cell(79, 20).style.fg]).to eq([red, red])
  end

  it "sends the new colour to a real terminal", skip: (Gem.win_platform? && "needs a Unix PTY") do
    out = pty_run(<<~RUBY)
      t = Ratatui::Terminal.new
      t.draw do |f|
        f.render_widget(Ratatui::Widgets::Paragraph.new("abc"), f.area)
        f.set_cell_style(1, 0, Ratatui::Style.new.fg(:red))
      end
      t.close
    RUBY
    # 38;5;1 selects the red foreground; only control sequences may follow before "b".
    expect(out).to match(/a(\e\[[\d;]*[A-Za-z])*\e\[38;5;1[\d;]*m(\e\[[\d;]*[A-Za-z])*b/)
  end
end

# A draw block suspended in a fiber keeps its frame on that fiber's stack, so the
# stack has to last as long as the frame can be used. A failure here is a crash,
# so each case runs in a child.
RSpec.describe "Ratatui::Frame of a suspended draw block" do
  # Leaves ratatui and `churn` to the script: churn overwrites the stack, frees
  # what nothing refers to and, where it can, moves every movable object.
  def run_child(script)
    prelude = <<~RUBY
      require "ratatui"
      Process.setrlimit(:CORE, 0) if Process.const_defined?(:RLIMIT_CORE)
      def recurse(depth) = depth.zero? ? nil : recurse(depth - 1)
      def churn
        recurse(200)
        20.times { GC.start; Array.new(500) { Fiber.new { "x" * 100 }.resume } }
        GC.compact if GC.respond_to?(:compact)
      end
    RUBY
    lib = File.expand_path("../lib", __dir__)
    output, status = Open3.capture2e(RbConfig.ruby, "-I", lib, "-e", prelude + script)
    expect(status.success?).to be(true), output[0, 2000]
    output
  end

  # Every frame method, then what they drew.
  let(:use_frame) do
    <<~RUBY
      f.render_widget(Ratatui::Widgets::Paragraph.new("again"), f.area)
      f.render_full("kept")
      f.set_cell_style(0, 0, Ratatui::Style.new.fg(:red))
      f.set_cursor_position(1, 1)
      print f.area.width, "x", f.area.height, " ", f.cell(0, 0).symbol, f.cell(0, 0).style.fg
    RUBY
  end

  it "keeps the frame usable after the enumerator that suspended it is dropped" do
    output = run_child(<<~RUBY + use_frame)
      def escaped(t) = Enumerator.new { |y| t.draw { |f| y << f } }.next
      t = Ratatui::Terminal.test(20, 5)
      f = escaped(t)
      churn
    RUBY
    expect(output[/\d+x\d+ .*/]).to eq("20x5 kRed")
  end

  it "keeps the frame usable after the fiber that suspended it and the terminal are dropped" do
    output = run_child(<<~RUBY + use_frame)
      def escaped
        frame = nil
        t = Ratatui::Terminal.test(20, 5)
        Fiber.new { t.draw { |f| frame = f; Fiber.yield } }.resume
        frame
      end
      f = escaped
      churn
    RUBY
    expect(output[/\d+x\d+ .*/]).to eq("20x5 kRed")
  end

  # Ruby 3.1 frees every object at exit, also a terminal whose draw block is
  # still suspended. A test terminal has no screen to give back.
  it "drops a test terminal with a suspended draw block without a word" do
    output = run_child(<<~RUBY)
      t = Ratatui::Terminal.test(20, 5)
      Fiber.new { t.draw { |f| Fiber.yield } }.resume
      print "done"
    RUBY
    expect(output).to eq("done")
  end

  # The fiber is never resumed and its thread is gone, so the block never ends.
  it "keeps the frame usable after the thread of its suspended fiber has ended" do
    output = run_child(<<~RUBY + use_frame)
      t = Ratatui::Terminal.test(20, 5)
      f = Thread.new do
        frame = nil
        Fiber.new { t.draw { |drawn| frame = drawn; Fiber.yield } }.resume
        frame
      end.value
      churn
    RUBY
    expect(output[/\d+x\d+ .*/]).to eq("20x5 kRed")
  end

  it "lets another fiber and thread use it, and refuses to close the terminal meanwhile" do
    output = run_child(<<~RUBY)
      t = Ratatui::Terminal.test(20, 5)
      frame = nil
      drawing = Fiber.new { t.draw { |f| frame = f; Fiber.yield }; "done" }
      drawing.resume
      print Fiber.new { frame.render_full("abc"); frame.cell(0, 0).symbol }.resume
      print Thread.new { frame.cell(1, 0).symbol }.value
      begin
        t.close
      rescue RuntimeError => e
        print " ", e.message
      end
      churn
      print " ", drawing.resume, " ", t.line(0).strip
      begin
        frame.cell(0, 0)
      rescue RuntimeError => e
        print " ", e.message
      end
    RUBY
    expect(output).to eq("ab Terminal is busy inside a draw block done abc " \
                         "Ratatui::Frame used outside of its draw block")
  end

  # Frames and their fibers refer to each other; nothing else may keep them.
  it "frees abandoned frames and their fibers" do
    output = run_child(<<~RUBY)
      100.times { Enumerator.new { |y| Ratatui::Terminal.test(2, 1).draw { |f| y << f } }.next }
      churn
      print "frames=", ObjectSpace.each_object(Ratatui::Frame).count
    RUBY
    expect(Integer(output[/frames=(\d+)/, 1])).to be < 20
  end

  # to_str is the one place where rendering runs Ruby code, which can end the
  # draw while the frame is about to be used.
  %w[render_full render_widget].each do |method|
    it "raises from #{method} when the widget's to_str ends the draw" do
      output = run_child(<<~RUBY)
        t = Ratatui::Terminal.test(20, 5)
        frame = nil
        drawing = Fiber.new { t.draw { |f| frame = f; Fiber.yield } }
        drawing.resume
        area = frame.area
        late = Object.new
        late.define_singleton_method(:to_str) { drawing.resume; "late" }
        begin
          #{method == "render_full" ? "frame.render_full(late)" : "frame.render_widget(late, area)"}
          print "rendered"
        rescue RuntimeError => e
          print e.message
        end
      RUBY
      expect(output).to eq("Ratatui::Frame used outside of its draw block")
    end
  end

  # A String in another encoding is converted as it is rendered. The first such
  # conversion loads a converter, and loading walks $LOAD_PATH, which here holds
  # an object whose to_path ends the draw and collects the garbage.
  # The bytes stay escaped here because they are written into the child source.
  %w[render_full render_widget].product([["EUC-KR", "\\xC7\\xD1"], ["Shift_JIS", "\\x93\\xFA"]])
                               .each do |method, (encoding, bytes)|
    it "raises from #{method} when loading the #{encoding} converter ends the draw" do
      output = run_child(<<~RUBY)
        t = Ratatui::Terminal.test(20, 5)
        frame = nil
        drawing = Fiber.new { t.draw { |f| frame = f; Fiber.yield } }
        drawing.resume
        area = frame.area
        text = "#{bytes}".dup.force_encoding("#{encoding}")
        ended = false
        hook = Object.new
        hook.define_singleton_method(:to_path) do
          unless ended
            ended = true
            drawing.resume
            churn
          end
          "/nonexistent"
        end
        $LOAD_PATH.unshift(hook)
        begin
          #{method == "render_full" ? "frame.render_full(text)" : "frame.render_widget(text, area)"}
          print "rendered"
        rescue RuntimeError => e
          print e.message
        end
        print " while loading: ", ended
      RUBY
      expect(output.lines.last).to eq("Ratatui::Frame used outside of its draw block while loading: true")
    end
  end

  it "renders a String of another encoding into a live frame" do
    terminal = Ratatui::Terminal.test(4, 1)
    terminal.draw { |frame| frame.render_full("\xC7\xD1".dup.force_encoding("EUC-KR")) }
    expect(terminal.cell(0, 0).symbol).to eq("\uD55C")
  end
end
