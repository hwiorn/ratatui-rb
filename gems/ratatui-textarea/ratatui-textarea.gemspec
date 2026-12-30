# frozen_string_literal: true

require_relative "lib/ratatui/textarea/version"

Gem::Specification.new do |spec|
  spec.name = "ratatui-textarea"
  spec.version = Ratatui::TextArea::VERSION
  spec.authors = ["Tim Lee"]
  spec.email = ["hwiorn@gmail.com"]

  spec.summary = "A multi line text editor for ratatui-rb"
  spec.description = <<~DESC
    ratatui-textarea adds a text editor to ratatui-rb. The editor owns the
    text, the cursor and the selection, and it draws into a frame during a
    draw block or into a buffer for a test. It is pure Ruby, so installing it
    needs no Rust toolchain.
  DESC
  spec.homepage = "https://github.com/hwiorn/ratatui-rb"
  spec.license = "MIT"
  spec.required_ruby_version = ">= 3.1"

  spec.files = Dir[
    "lib/**/*.rb",
    "sig/**/*.rbs",
    "LICENSE",
    "README.md"
  ]
  spec.require_paths = ["lib"]

  # The seam this gem draws with (Frame#set_cell) arrives in ratatui-rb 0.6.0.
  spec.add_dependency "ratatui-rb", "~> 0.6", ">= 0.6.0"

  spec.add_development_dependency "rake", "~> 13.0"
  spec.add_development_dependency "rspec", "~> 3.13"
  spec.add_development_dependency "rbs", ">= 3.6", "< 5"

  spec.metadata["rubygems_mfa_required"] = "true"
  spec.metadata["source_code_uri"] = spec.homepage
  spec.metadata["bug_tracker_uri"] = "#{spec.homepage}/issues"
end
