# frozen_string_literal: true

require "digest"
require "json"
require "ratatui"

module Profile
  SAMPLES = 31
  BATCH = 10

  def self.percentile(values, fraction)
    values.sort.fetch((values.length * fraction).ceil - 1)
  end

  def self.compare(current, base)
    rows = current.fetch("cases")
    prior = base.fetch("cases")
    unless current.fetch("runtime") == base.fetch("runtime") && rows.keys.sort == prior.keys.sort
      raise ArgumentError, "benchmark conditions differ"
    end
    rows.to_h do |name, row|
      old = prior.fetch(name)
      raise ArgumentError, "output differs: #{name}" unless old.fetch("output") == row.fetch("output")

      [name, row.fetch("p50_us").fdiv(old.fetch("p50_us"))]
    end
  end

  def self.measure(operation, snapshot)
    BATCH.times(&operation)
    times = []
    allocations = []
    SAMPLES.times do
      before = GC.stat(:total_allocated_objects)
      start = Process.clock_gettime(Process::CLOCK_MONOTONIC, :nanosecond)
      BATCH.times(&operation)
      elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC, :nanosecond) - start
      allocations << (GC.stat(:total_allocated_objects) - before).fdiv(BATCH)
      times << elapsed.fdiv(BATCH * 1000)
    end
    { "p50_us" => percentile(times, 0.5), "p95_us" => percentile(times, 0.95),
      "ruby_objects" => percentile(allocations, 0.5),
      "output" => Digest::SHA256.hexdigest(JSON.generate(snapshot.call)) }
  end

  def self.screen(width, height)
    terminal = Ratatui::Terminal.test(width, height)
    paragraph = Ratatui::Widgets::Paragraph
    rows = {}
    snapshot = -> { terminal.lines }
    { "ascii" => "Hello", "korean" => "안녕하세요" }.each do |label, text|
      source = Array.new(200) { |i| "#{i} #{text}" }.join("\n")
      widget = paragraph.new(source)
      operations = {
        "reuse" => -> { terminal.draw { |frame| frame.render_widget(widget, frame.area) } },
        "rebuild" => -> { terminal.draw { |frame| frame.render_widget(paragraph.new(source), frame.area) } },
        "scroll" => ->(i) { terminal.draw { |frame| frame.render_widget(widget.scroll(i, 0), frame.area) } }
      }
      operations.each do |name, op|
        rows["#{label}/#{name}"] = measure(->(i) { name == "scroll" ? op.call(i) : op.call }, snapshot)
        expected = name == "scroll" ? BATCH - 1 : 0
        raise "incorrect viewport" unless terminal.lines.first.start_with?("#{expected} ")
      end
      raise "rebuild mismatch" unless rows["#{label}/reuse"]["output"] == rows["#{label}/rebuild"]["output"]
    end
    { "clone" => -> { terminal.buffer.lines }, "direct" => snapshot }.each do |name, reader|
      rows["snapshot/#{name}"] = measure(->(_i) { reader.call }, reader)
    end
    raise "snapshot mismatch" unless terminal.lines == terminal.buffer.lines

    rows.transform_keys { |name| "#{width}x#{height}/#{name}" }
  ensure
    terminal&.close
  end
end

if $PROGRAM_NAME == __FILE__
  report = { "runtime" => [RUBY_DESCRIPTION, Profile::SAMPLES, Profile::BATCH],
             "cases" => Profile.screen(80, 24).merge(Profile.screen(200, 60)) }
  ratios = ARGV.first && Profile.compare(report, JSON.parse(File.read(ARGV.first)))
  warn "case                              p50 us    p95 us  Ruby obj/op  p50 ratio"
  report["cases"].sort_by { |_, row| -row["p95_us"] }.each do |name, row|
    warn format("%-31s %8.2f %9.2f %12.1f %s", name, row["p50_us"], row["p95_us"],
                row["ruby_objects"], ratios ? format("%8.2fx", ratios.fetch(name)) : "")
  end
  puts JSON.pretty_generate(report)
end
