# frozen_string_literal: true
require "ratatui"
require "ratatui/image"
require "ratatui/tachyonfx"
abort "wrong core version" unless Ratatui::VERSION == "0.6.5"
abi = RUBY_VERSION.split(".").first(2).join(".")
# `source` checks gems that were compiled during their installation.
unless ARGV == ["source"]
  core_spec = Gem.loaded_specs.fetch("ratatui-rb")
  abort "core source build used" if core_spec.platform.to_s == "ruby"
  %w[image tachyonfx].each do |name|
    spec = Gem.loaded_specs.fetch("ratatui-#{name}")
    abort "source fallback instead of binary: #{name}" if spec.platform.to_s == "ruby"
    abort "build extensions present" unless spec.extensions.empty?
    abort "build dependency present" if spec.dependencies.any? { |dependency| dependency.name == "rb_sys" }
    binary = name == "image" ? "ratatui_image_rb" : "ratatui_tachyonfx"
    abort "wrong ABI" unless $LOADED_FEATURES.any? { |path| path.include?("/ratatui/#{abi}/#{binary}.") }
  end
end
png = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGP4z8AAAAMBAQDJ/pLvAAAAAElFTkSuQmCC".unpack1("m0")
abort "image encode" unless Ratatui::Image.encode(png, "kitty", 2, 2, 7).size == 4
abort "fade" unless Ratatui::Tachyonfx.fade_rgb(["a"], [[0, 0, 0]], [255, 0, 0], 100, 100) == [[255, 0, 0]]
area = Ratatui::Rect.new(0, 0, 3, 2)
buffer = Ratatui::Buffer.filled(area, Ratatui::Cell.new("x").set_fg(:red))
Ratatui::Tachyonfx::FadeTo.new([1, 2, 3], duration_ms: 100).render(buffer, area, elapsed_ms: 100)
abort "fade of a buffer" unless buffer.cell(2, 1).style.fg == Ratatui::Color.rgb(1, 2, 3)
image = Ratatui::Image::ProtocolImage.new(png, protocol: "kitty", width: 2, height: 2)
image.render(buffer, area)
abort "image drawing" unless buffer.cell(0, 0).symbol.include?("\e_G") && buffer.cell(2, 0).symbol == "x"
puts "OPTIONAL NATIVE BINARY SMOKE PASSED (Ruby #{abi})"
