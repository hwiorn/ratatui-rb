# frozen_string_literal: true

require_relative "lib/ratatui/tui_widgets/version"

Gem::Specification.new do |spec|
  spec.name = "ratatui-tui-widgets"
  spec.version = Ratatui::Widgets::TuiWidgets::VERSION
  spec.authors = ["Tim Lee"]
  spec.email = ["hwiorn@gmail.com"]

  spec.summary = "The tui-widgets collection for ratatui-rb"
  spec.description = <<~DESC
    ratatui-tui-widgets brings the tui-widgets collection to ratatui-rb: a
    playing card, popup, equalizer, box and pixel text, text prompt, QR code
    and scrollable buffer. This extension is pure Ruby; the core dependency
    has its own native build requirements.
  DESC
  spec.homepage = "https://github.com/hwiorn/ratatui-rb"
  spec.license = "MIT"
  spec.required_ruby_version = ">= 3.1"

  spec.files = Dir[
    "lib/**/*.rb",
    "sig/**/*.rbs",
    "LICENSE",
    "README.md",
    "THIRD_PARTY_LICENSES.md"
  ]
  spec.require_paths = ["lib"]

  # The seam this gem draws with (Frame#set_cell) arrives in ratatui-rb 0.6.0.
  spec.add_dependency "ratatui-rb", "~> 0.6", ">= 0.6.4"

  spec.add_dependency "rqrcode", "~> 2.2"

  spec.add_development_dependency "rake", "~> 13.0"
  spec.add_development_dependency "rspec", "~> 3.13"
  spec.add_development_dependency "rbs", ">= 3.6", "< 5"

  spec.metadata["rubygems_mfa_required"] = "true"
  spec.metadata["source_code_uri"] = spec.homepage
  spec.metadata["bug_tracker_uri"] = "#{spec.homepage}/issues"
end
