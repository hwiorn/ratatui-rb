# frozen_string_literal: true

require "ratatui"

spec = Gem.loaded_specs.fetch("ratatui-rb")
abort unless Ratatui.native_version == Ratatui::VERSION && spec.version.to_s == Ratatui::VERSION
# The source gem builds its extension on install; a native gem carries one per Ruby.
source = spec.platform.to_s == "ruby"
abort "extensions" unless spec.extensions == (source ? ["ext/ratatui_rb/extconf.rb"] : [])
files = %w[sig/ratatui.rbs LICENSE THIRD_PARTY_LICENSES]
abort "missing files" unless files.all? { |file| File.file?(File.join(spec.full_gem_path, file)) }
abi = RUBY_VERSION.split(".").first(2).join(".")
abort "ABI" unless source || $LOADED_FEATURES.any? { |path| path.include?("/ratatui/#{abi}/ratatui_rb.") }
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

  # A test terminal accepts the modes and writes nothing.
  terminal.enable_bracketed_paste
  terminal.enable_keyboard_enhancement
  terminal.enable_mouse(motion: :all)
  terminal.draw(synchronized: true) do |frame|
    frame.render_full(message)
    frame.set_cell_style(0, 0, Ratatui::Style.new.fg(:red))
    abort "frame cell" unless frame.cell(0, 0).symbol == "H"
  end
  terminal.disable_mouse
  terminal.disable_keyboard_enhancement
  terminal.disable_bracketed_paste
ensure
  terminal.close
end

# A 4 x 2 red bitmap, so that the image decoders and encoders run.
pixels = "\x00\x00\xff".b * 8
header = [40, 4, 2, 1, 24, 0, pixels.bytesize, 2835, 2835, 0, 0].pack("Vl<l<vvVVl<l<VV")
bitmap = "BM".b + [54 + pixels.bytesize, 0, 54].pack("VVV") + header + pixels
image = Ratatui::ImageData.fit(bitmap, max_width: 2, max_height: 2, max_bytes: 10_000)
abort "image" unless image.width == 2 && image.height == 1 && image.mime_type == "image/png"
