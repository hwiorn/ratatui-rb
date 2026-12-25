# frozen_string_literal: true

require_relative "lib/ratatui/version"

Gem::Specification.new do |spec|
  spec.name = "ratatui-rb"
  spec.version = Ratatui::VERSION
  spec.authors = ["Tim Lee"]
  spec.email = ["hwiorn@gmail.com"]

  spec.summary = "Native Ruby bindings for the ratatui terminal UI library"
  spec.description = <<~DESC
    ratatui-rb exposes the ratatui Rust crate's API to Ruby through a native
    extension (built with magnus and rb_sys), so you can build terminal user
    interfaces — widgets, layout, styling, the immediate-mode Terminal/Frame
    draw loop, and crossterm events — directly from Ruby. MIT licensed, with no
    dependency on any GPL-licensed binding.
  DESC
  spec.homepage = "https://github.com/hwiorn/ratatui-rb"
  spec.license = "MIT"
  spec.required_ruby_version = ">= 3.1"

  # The packaged gem must carry everything cargo needs to compile on install:
  # the extension crate (ext/), the patched crate the workspace puts in place of
  # crossterm (crates/) AND the workspace manifest + lockfile at the gem root, so
  # the crate resolves as a workspace member with pinned dependencies.
  spec.files = Dir[
    "lib/**/*.rb",
    "ext/**/*.{rs,toml,rb}",
    "crates/crossterm/{Cargo.toml,LICENSE,RATATUI_RB.md,ratatui-rb.patch}",
    "crates/crossterm/src/**/*.rs",
    "Cargo.toml",
    "Cargo.lock",
    "sig/**/*.rbs",
    "docs/**/*.md",
    "LICENSE",
    "THIRD_PARTY_LICENSES",
    "README.md"
  ]
  spec.require_paths = ["lib"]
  spec.extensions = ["ext/ratatui_rb/extconf.rb"]

  # rb_sys provides create_rust_makefile, invoked by extconf.rb at install time
  # to compile the Rust crate (a Rust toolchain / cargo must be available).
  spec.add_dependency "rb_sys", "~> 0.9.97"

  spec.add_development_dependency "rake", "~> 13.0"
  spec.add_development_dependency "rake-compiler", "~> 1.2"
  spec.add_development_dependency "rspec", "~> 3.13"
  spec.add_development_dependency "rbs", ">= 3.6", "< 5"

  spec.metadata["rubygems_mfa_required"] = "true"
  spec.metadata["cargo_crate_name"] = "ratatui_rb"
  spec.metadata["source_code_uri"] = spec.homepage
  spec.metadata["documentation_uri"] = "#{spec.homepage}/tree/main/docs"
  spec.metadata["bug_tracker_uri"] = "#{spec.homepage}/issues"
end
