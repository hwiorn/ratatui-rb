# frozen_string_literal: true
require "ratatui"
require "ratatui/image"
require "ratatui/tachyonfx"
abort "wrong core version" unless Ratatui::VERSION == "0.6.3"
core_spec = Gem.loaded_specs.fetch("ratatui-rb")
abort "core source build used" if core_spec.platform.to_s == "ruby"
abi = RUBY_VERSION.split(".").first(2).join(".")
%w[image tachyonfx].each do |name|
  spec = Gem.loaded_specs.fetch("ratatui-#{name}")
  abort "source fallback instead of binary: #{name}" if spec.platform.to_s == "ruby"
  abort "build extensions present" unless spec.extensions.empty?
  abort "build dependency present" if spec.dependencies.any? { |dependency| dependency.name == "rb_sys" }
  binary = name == "image" ? "ratatui_image_rb" : "ratatui_tachyonfx"
  abort "wrong ABI" unless $LOADED_FEATURES.any? { |path| path.include?("/ratatui/#{abi}/#{binary}.") }
end
png = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGP4z8AAAAMBAQDJ/pLvAAAAAElFTkSuQmCC".unpack1("m0")
abort "image encode" unless Ratatui::Image.encode(png, "kitty", 2, 2, 7).size == 4
abort "fade" unless Ratatui::Tachyonfx.fade_rgb(["a"], [[0, 0, 0]], [255, 0, 0], 100, 100) == [[255, 0, 0]]
puts "OPTIONAL NATIVE BINARY SMOKE PASSED (Ruby #{abi})"
