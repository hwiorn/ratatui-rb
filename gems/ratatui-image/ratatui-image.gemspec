# frozen_string_literal: true
Gem::Specification.new do |spec|
  spec.name = "ratatui-image"
  spec.version = "0.1.3"
  spec.authors = ["Tim Lee"]
  spec.email = ["hwiorn@gmail.com"]
  spec.summary = "Value-based ratatui-image protocol encoding"
  spec.description = "An initial native PNG/JPEG encoder binding for Kitty and Sixel, with an explicit value-based Frame renderer."
  spec.homepage = "https://github.com/hwiorn/ratatui-rb"
  spec.license = "MIT"
  spec.required_ruby_version = ">= 3.1"
  spec.files = Dir["lib/**/*.rb", "sig/**/*.rbs", "ext/**/*.{rb,rs,toml,lock}", "README.md", "LICENSE", "THIRD_PARTY_LICENSES"].reject { |path| path.include?("/target/") }
  spec.require_paths = ["lib"]
  spec.extensions = ["ext/ratatui_image/extconf.rb"]
  spec.add_dependency "ratatui-rb", "~> 0.6", ">= 0.6.4"
  spec.add_dependency "rb_sys", "~> 0.9.128"
  spec.metadata["rubygems_mfa_required"] = "true"
end
