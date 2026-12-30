# frozen_string_literal: true

require_relative "lib/ratatui/spinner/version"

Gem::Specification.new do |spec|
  spec.name = "ratatui-spinner"
  spec.version = Ratatui::Spinner::VERSION
  spec.authors = ["Tim Lee"]
  spec.email = ["hwiorn@gmail.com"]

  spec.summary = "Spinner animations for ratatui-rb"
  spec.description = <<~DESC
    ratatui-spinner adds spinner animations to ratatui-rb. The spinner owns
    the tick, so the application decides when the animation advances, and it
    draws into a frame during a draw block or into a buffer for a test. It is
    pure Ruby, so installing it needs no Rust toolchain.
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
