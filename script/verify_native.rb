# frozen_string_literal: true

require "ratatui"

spec = Gem.loaded_specs.fetch("ratatui-rb")
abort unless Ratatui.native_version == Ratatui::VERSION && spec.version.to_s == Ratatui::VERSION
abort unless spec.extensions.empty? && File.file?(File.join(spec.full_gem_path, "sig/ratatui.rbs"))
abi = RUBY_VERSION.split(".").first(2).join(".")
abort unless $LOADED_FEATURES.any? { |path| path.include?("/ratatui/#{abi}/ratatui_rb.") }
w = Ratatui::Widgets
terminal = Ratatui::Terminal.test(12, 2)
begin
  message = Ratatui::Line.new(["Hello", Ratatui::Span.raw("!")])
  terminal.draw { |frame| frame.render_full(message) }
  abort "text snapshot" unless terminal.line(0).strip == "Hello!" && terminal.cell(0, 0).symbol == "H"

  table = w::Table.new([["one"], ["two"], ["three"]], [12])
  state = w::TableState.new
  state.select(2)
  state.offset = 1
  terminal.draw { |frame| frame.render_full(table, state) }
  abort "table viewport" unless terminal.lines.map(&:strip) == %w[two three]
ensure
  terminal.close
end
