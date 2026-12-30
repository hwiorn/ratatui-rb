# frozen_string_literal: true

require_relative "lib/ratatui/interact/version"

Gem::Specification.new do |spec|
  spec.name = "ratatui-interact"
  spec.version = Ratatui::Interact::VERSION
  spec.authors = ["Tim Lee"]
  spec.email = ["hwiorn@gmail.com"]

  spec.summary = "Focus and mouse handling for ratatui-rb"
  spec.description = <<~DESC
    ratatui-interact brings the focus and the mouse handling of the
    ratatui-interact crate to ratatui-rb: a focus manager that keeps the
    order of the components, a mouse router that sends the events to the
    component under the cursor and a router that ties the two together.
    It is pure Ruby, so installing it needs no Rust toolchain.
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

  # This gem only needs the geometry of the core library, so it also runs
  # with the ratatui-rb 0.3.0 that is already published.
  spec.add_dependency "ratatui-rb", "~> 0.3"

  spec.add_development_dependency "rake", "~> 13.0"
  spec.add_development_dependency "rspec", "~> 3.13"
  spec.add_development_dependency "rbs", ">= 3.6", "< 5"

  spec.metadata["rubygems_mfa_required"] = "true"
  spec.metadata["source_code_uri"] = spec.homepage
  spec.metadata["bug_tracker_uri"] = "#{spec.homepage}/issues"
end
