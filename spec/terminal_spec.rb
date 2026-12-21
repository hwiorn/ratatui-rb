# frozen_string_literal: true

require "spec_helper"

# Lifecycle guards for Terminal/Frame: a closed terminal must refuse further
# drawing, and a frame must not be usable outside its draw block.
RSpec.describe "Ratatui::Terminal lifecycle" do
  it "reports closed? and is idempotent on close" do
    terminal = Ratatui::Terminal.test(10, 4)
    expect(terminal.closed?).to be(false)
    terminal.close
    expect(terminal.closed?).to be(true)
    expect { terminal.close }.not_to raise_error
  end

  it "refuses to draw after the terminal is closed" do
    terminal = Ratatui::Terminal.test(10, 4)
    terminal.close
    expect { terminal.draw { |frame| frame.area } }
      .to raise_error(RuntimeError, /closed/)
  end

  it "refuses other operations after close" do
    terminal = Ratatui::Terminal.test(10, 4)
    terminal.close
    expect { terminal.size }.to raise_error(RuntimeError, /closed/)
    expect { terminal.buffer }.to raise_error(RuntimeError, /closed/)
  end

  it "raises when a frame is used outside its draw block" do
    terminal = Ratatui::Terminal.test(10, 4)
    escaped = nil
    terminal.draw { |frame| escaped = frame }
    expect { escaped.area }.to raise_error(RuntimeError, /draw block/)
  end
end

require "open3"

RSpec.describe "Terminal re-entry" do
  it "raises a recoverable Ruby error instead of terminating the process" do
    output, status = Open3.capture2e(RbConfig.ruby, "-Ilib", "-rratatui", "-e", <<~'RUBY')
      terminal = Ratatui::Terminal.test(8, 3)
      %i[size buffer clear hide_cursor show_cursor close draw].each do |operation|
        begin
          terminal.draw { terminal.public_send(operation) {} }
          abort "allowed #{operation}"
        rescue RuntimeError => error
          raise unless error.message.include?("draw block")
        end
        abort "closed early" if terminal.closed?
        terminal.draw { |frame| frame.area }
      end
      terminal.close
    RUBY
    expect(status.success?).to be(true), output
  end
end

RSpec.describe "draw block lifetime" do
  let(:terminal) { Ratatui::Terminal.test(1, 1) }

  after { terminal.close }

  it "draws without allocating a Proc for each frame" do
    10.times { terminal.draw {} }
    before = GC.stat(:total_allocated_objects)
    100.times { terminal.draw {} }
    expect(GC.stat(:total_allocated_objects) - before).to be < 350
  end

  it "expires failed frames even during a later draw" do
    escaped = nil
    expect { terminal.draw { |frame| escaped = frame; raise "failed frame" } }.to raise_error("failed frame")
    terminal.draw do |current|
      expect { escaped.area }.to raise_error(RuntimeError, /draw block/)
      expect(current.area.width).to eq(1)
    end
    expect { terminal.draw }.to raise_error(ArgumentError)
  end
end
