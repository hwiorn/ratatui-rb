# frozen_string_literal: true

require "ratatui"

spec = Gem.loaded_specs.fetch("ratatui-rb")
abort unless Ratatui.native_version == Ratatui::VERSION && spec.version.to_s == Ratatui::VERSION
abort unless spec.extensions.empty? && File.file?(File.join(spec.full_gem_path, "sig/ratatui.rbs"))
abi = RUBY_VERSION.split(".").first(2).join(".")
abort unless $LOADED_FEATURES.any? { |path| path.include?("/ratatui/#{abi}/ratatui_rb.") }
t = Ratatui::Terminal.test(5, 1)
t.draw { |frame| frame.render_widget("Hello", frame.area) }
abort unless t.buffer.lines == ["Hello"]
t.close
