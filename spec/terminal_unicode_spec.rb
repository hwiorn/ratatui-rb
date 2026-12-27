# frozen_string_literal: true

require "spec_helper"
require_relative "support/input_pty" unless Gem.win_platform?

RSpec.describe "Ratatui::Events Unicode input", skip: (Gem.win_platform? && "needs a Unix PTY") do
  let(:driver) { InputPtyDriver.new(enhanced: false) }

  def key(name, *modifiers) = { type: :key, key: name, modifiers: modifiers, kind: :press }

  def paste(text) = { type: :paste, text: text }

  def pasted(body) = "\e[200~".b + body.b + "\e[201~".b

  def sentinel = key("!")

  def expect_all(cases)
    actual = driver.run_all(cases.transform_values(&:first))
    expected = cases.transform_values(&:last)
    wrong = expected.keys.reject { |label| actual[label] == expected[label] }
    expect(actual.slice(*wrong)).to eq(expected.slice(*wrong))
    actual
  end

  def truncated_prefixes
    ["C2", "E2", "E2 82", "F0", "F0 9F", "F0 9F 98"]
  end

  def invalid_sequences
    ["80", "BF", "FF", "FE", "C0", "C1", "C0 AF", "F5", "ED A0", "ED A0 80", "E0 80",
     "E0 80 80", "F0 80 80 80", "F4 90", "F4 90 80 80"]
  end

  def bytes_of(hex) = hex.split.map { |byte| byte.to_i(16) }.pack("C*")

  def following_keys
    {
      "ascii" => ["x".b, [key("x")]],
      "enter" => ["\r".b, [key(:enter)]],
      "tab" => ["\t".b, [key(:tab)]],
      "ctrl+c" => ["\x03".b, [key("c", :ctrl)]],
      "hangul" => ["한".b, [key("한")]],
      "emoji" => ["😀".b, [key("😀")]],
      "up" => ["\e[A".b, [key(:up)]],
      "paste" => [pasted("a\x03b"), [paste("a\x03b")]],
      "alt+é" => ["\eé".b, [key("é", :alt)]]
    }
  end

  # allium:native-unicode-recovery
  it "delivers each scalar once across arbitrary splits" do
    texts = ["é", "한", "😀", "中", "ᄒ", "ᅡ", "e\u0301", "👩‍💻", "\u{7F6}", "\u{FFFF}", "\u{10FFFF}"]
    cases = {}
    texts.each do |text|
      events = text.each_char.map { |char| key(char) } + [sentinel]
      cases["#{text.inspect} whole"] = [["#{text}!"], [events]]
      (1...text.bytesize).each do |index|
        head = text.b.byteslice(0, index)
        tail = text.b.byteslice(index, text.bytesize - index)
        first = head.dup.force_encoding("UTF-8").scrub("").each_char.map { |char| key(char) }
        cases["#{text.inspect} split at #{index}"] = [[head, "#{tail}!".b], [first, events.drop(first.size)]]
      end
    end
    cases["한 byte by byte"] = [["\xED".b, "\x95".b, "\x9C!".b], [[], [], [key("한"), sentinel]]]
    cases["Alt+é split after the lead"] = [["\e\xC3".b, "\xA9!".b], [[], [key("é", :alt), sentinel]]]
    cases["Alt+한 split after the lead"] = [["\e\xED".b, "\x95\x9C!".b], [[], [key("한", :alt), sentinel]]]

    actual = expect_all(cases)

    names = actual.values.flatten.map { |event| event[:key] }.grep(String)
    expect(names.map { |name| [name.encoding, name.valid_encoding?] }.uniq).to eq([[Encoding::UTF_8, true]])
  end

  # allium:native-unicode-recovery
  it "recovers each next legal key after invalid input", :aggregate_failures do
    cases = {}
    (truncated_prefixes + invalid_sequences).each do |prefix|
      following_keys.each do |name, (bytes, events)|
        cases["#{prefix} then #{name}"] = [[bytes_of(prefix) + bytes + "!".b], [events + [sentinel]]]
      end
      cases["#{prefix} then a later Esc"] = [[bytes_of(prefix) + "\e".b, "!".b], [[key(:esc)], [sentinel]]]
    end
    expect_all(cases)

    alt = {}
    ["E2", "E2 82", "F0 9F", "C0", "FF", "ED A0 80"].each do |prefix|
      following_keys.slice("ascii", "enter", "ctrl+c", "hangul", "up").each do |name, (bytes, events)|
        alt["Alt #{prefix} then #{name}"] = ["\e".b + bytes_of(prefix) + bytes + "!".b, events + [sentinel]]
      end
    end
    actual = driver.run_all(alt.transform_values { |input, _| [input] })
    # The requirement leaves open whether the ESC of a malformed Alt key survives.
    wrong = alt.reject { |label, (_, events)| [events, [key(:esc), *events]].include?(actual[label].first) }
    expect(actual.slice(*wrong.keys)).to eq(wrong.transform_values { |_, events| [events] })
  end

  # allium:native-unicode-recovery
  it "never treats pasted controls as typed keys" do
    body = "ab\x03\r\tq"
    cases = { "control: valid paste" => [["x".b + pasted(body) + "!".b], [[key("x"), paste(body), sentinel]]] }
    ["E2", "E2 82", "F0", "F0 9F", "F0 9F 98", "C0", "ED A0", "FF"].each do |prefix|
      expected = [paste(body), sentinel]
      cases["#{prefix} before a paste"] = [[bytes_of(prefix) + pasted(body) + "!".b], [expected]]
      cases["#{prefix} polled, then a paste"] = [[bytes_of(prefix), pasted(body) + "!".b], [[], expected]]
    end
    marker = "\e[200~".b
    # A lone ESC that arrives first is the Esc key, so splits start after "ESC [".
    (2...marker.bytesize).each do |index|
      cases["start marker split at #{index}"] =
        [[marker.byteslice(0, index), marker.byteslice(index, 6) + "#{body}\e[201~!".b],
         [[], [paste(body), sentinel]]]
    end
    long = "#{"a" * 1017}한한한\x03z"
    cases["scalar across the 1024 byte read"] = [[pasted(long) + "!".b], [[paste(long), sentinel]]]

    expect_all(cases)
  end

  # allium:native-unicode-recovery
  it "returns from a partial input poll without losing a later key" do
    cases = {
      "control: completed scalar" => [["\xED\x95".b, "\x9C!".b], [[], [key("한"), sentinel]]]
    }
    truncated_prefixes.each do |prefix|
      following_keys.slice("ascii", "enter", "ctrl+c", "hangul", "up").each do |name, (bytes, events)|
        cases["#{prefix} polled, then #{name}"] =
          [[bytes_of(prefix), bytes + "!".b], [[], events + [sentinel]]]
      end
    end

    expect_all(cases)
  end

  # allium:native-unicode-recovery
  it "keeps invalid text from poisoning later drawing or key input" do
    malformed = "\xE2\x82x\xFF\xE0\x80\x80\xF0\x9F".b
    replaced = "\uFFFDx#{"\uFFFD" * 5}"
    delivered = driver.run([pasted(malformed) + "한!".b])

    expect(delivered).to eq([[paste(replaced), key("한"), sentinel]])
    text = delivered.first.first[:text]
    expect([text.encoding, text.valid_encoding?]).to eq([Encoding::UTF_8, true])

    terminal = Ratatui::Terminal.test(6, 1)
    entry_points = {
      "Text.raw" => ->(string) { terminal.draw { |frame| frame.render_full(Ratatui::Text.raw(string)) } },
      "Line.raw" => ->(string) { terminal.draw { |frame| frame.render_full(Ratatui::Line.raw(string)) } },
      "Span.raw" => ->(string) { terminal.draw { |frame| frame.render_full(Ratatui::Span.raw(string)) } },
      "Cell.new" => ->(string) { Ratatui::Cell.new(string) },
      "Buffer#set_string" => lambda do |string|
        Ratatui::Buffer.empty(Ratatui::Rect.new(0, 0, 6, 1)).set_string(0, 0, string, Ratatui::Style.new)
      end,
      "Paragraph.new" => ->(string) { Ratatui::Widgets::Paragraph.new(string) },
      "render_full" => ->(string) { terminal.draw { |frame| frame.render_full(string) } },
      "render_widget" => ->(string) { terminal.draw { |frame| frame.render_widget(string, frame.area) } }
    }
    broken = {
      "truncated UTF-8" => "\xE2\x82".dup.force_encoding("UTF-8"),
      "invalid UTF-8" => "a\xFFb".dup.force_encoding("UTF-8"),
      "encoded surrogate" => "\xED\xA0\x80".dup.force_encoding("UTF-8"),
      "binary Hangul" => "한".b,
      "incomplete EUC-KR" => "\xC7".dup.force_encoding("EUC-KR")
    }
    expected_cells = ["한", " ", "é", "👩‍💻", " ", "!"]
    cells = -> { (0...6).map { |column| terminal.cell(column, 0).symbol } }

    entry_points.each do |entry, render|
      broken.each do |kind, string|
        expect { render.call(string) }.to raise_error(entry == "Paragraph.new" ? TypeError : EncodingError),
                                          "#{entry} with #{kind}"
        terminal.draw { |frame| frame.render_full("한é👩‍💻!") }
        expect(cells.call).to eq(expected_cells), "after #{entry} with #{kind}"
      end
    end
    terminal.draw { |frame| frame.render_full("\xC7\xD1".dup.force_encoding("EUC-KR")) }
    expect(cells.call.first).to eq("한")
  end
end

RSpec.describe "bounded terminal input", skip: Gem.win_platform? do
  # allium:bounded-paste
  it "drops oversized paste through a split terminator" do
    data = "a" * (8 * 1024 * 1024 + 1)
    events = InputPtyDriver.new(quiet: 5000).run(["\e[200~#{data}\x03\e[13u\e[20", "1~!"])
    expect(events.map { |part| part.map { |event| event[:type] == :key ? event[:key] : event[:type] } })
      .to eq([[], ["!"]])
  end
end
