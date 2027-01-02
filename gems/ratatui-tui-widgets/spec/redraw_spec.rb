# frozen_string_literal: true

# allium: docs/requirements/extension-hotpaths.allium default widget-redraw
RSpec.describe "Redrawing an unchanged widget" do
  let(:area) { Ratatui::Rect.new(0, 0, 80, 24) }

  def allocations
    GC.disable
    before = GC.stat(:total_allocated_objects)
    yield
    GC.stat(:total_allocated_objects) - before
  ensure
    GC.enable
  end

  def cells(buffer)
    buffer.content.map { |cell| [cell.symbol, cell.style] }
  end

  widgets = {
    "BigText" => [-> { Ratatui::Widgets::BigText.new("Hello 42", style: Ratatui::Style.new.fg(:red)) }, 250],
    "Equalizer" => [-> { Ratatui::Widgets::Equalizer.new(bands: Array.new(40) { |i| (i % 11) / 10.0 }) }, 250],
    "Popup" => [-> { Ratatui::Widgets::Popup.new(Array.new(15) { |i| "#{i} " + "한글 a\u0301 " * 20 }.join("\n")) }, 150],
    "QRCode" => [-> { Ratatui::Widgets::QRCode.new("https://example.com") }, 20]
  }
  widgets.each do |name, (build, limit)|
    it "allocates little for a #{name} and draws the same cells" do
      widget = build.call
      first = Ratatui::Buffer.empty(area)
      widget.render(first, area)
      again = Ratatui::Buffer.empty(area)
      expect(allocations { widget.render(again, area) }).to be <= limit
      expect(cells(again)).to eq(cells(first))
    end
  end

  it "draws every glyph as its pixels say, in every pixel size" do
    target_area = Ratatui::Rect.new(1, 1, 8, 8)
    style = Ratatui::Style.new.fg(:red).add_modifier(:bold)
    Ratatui::Widgets::BigText::PIXELS_PER_CELL.each do |size, (step_x, step_y)|
      (32..126).chain([0xE9, 0x3B1, 0x2588]).each do |code|
        character = [code].pack("U")
        glyph = Ratatui::Widgets::BigTextFonts.glyph(character)
        text = Ratatui::Widgets::BigText.new(character, pixel_size: size, style: style)
        drawn = Ratatui::Buffer.filled(Ratatui::Rect.new(0, 0, 10, 10), Ratatui::Cell.new("#").set_bg(:blue))
        expected = Ratatui::Buffer.filled(drawn.area, Ratatui::Cell.new("#").set_bg(:blue))
        text.render(drawn, target_area)
        (0...(glyph ? glyph.length : 0)).step(step_y).each_with_index do |row, y|
          (0...8).step(step_x).each_with_index do |column, x|
            symbol = text.send(:symbol_for_position, glyph, row, column)
            expected.set_cell(1 + x, 1 + y, Ratatui::Cell.new(symbol).set_style(style))
          end
        end
        expect(cells(drawn)).to eq(cells(expected)), "#{character.inspect} in #{size}"
      end
    end
  end

  it "follows a changed pixel size, style and popup body" do
    text = Ratatui::Widgets::BigText.new("A")
    body = +"one"
    popup = Ratatui::Widgets::Popup.new(body)
    draw = lambda do |widget|
      buffer = Ratatui::Buffer.empty(area)
      widget.render(buffer, area)
      cells(buffer)
    end
    draw.call(text)
    draw.call(popup)
    text.pixel_size = :quadrant
    text.style = Ratatui::Style.new.fg(:green)
    body << " two\n한글"
    expect(draw.call(text)).to eq(draw.call(Ratatui::Widgets::BigText.new("A", pixel_size: :quadrant, style: text.style)))
    expect(draw.call(popup)).to eq(draw.call(Ratatui::Widgets::Popup.new("one two\n한글")))
    narrow = Ratatui::Rect.new(0, 0, 6, 3)
    small = Array.new(2) { Ratatui::Buffer.empty(narrow) }
    popup.render(small[0], narrow)
    Ratatui::Widgets::Popup.new("one two\n한글").render(small[1], narrow)
    expect(cells(small[0])).to eq(cells(small[1]))
  end
end
