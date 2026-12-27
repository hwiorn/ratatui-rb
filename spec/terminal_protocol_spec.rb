# frozen_string_literal: true

require "spec_helper"
require_relative "support/input_pty" unless Gem.win_platform?

RSpec.describe "Ratatui::Events extended protocol input", skip: (Gem.win_platform? && "needs a Unix PTY") do
  let(:driver) { InputPtyDriver.new(enhanced: true) }

  def key(name, *modifiers, kind: :press) = { type: :key, key: name, modifiers: modifiers, kind: kind }

  def mouse(action, column, row, *modifiers)
    { type: :mouse, action: action, button: :left, column: column, row: row, modifiers: modifiers }
  end

  def paste(text) = { type: :paste, text: text }

  def every_modifier = %i[shift ctrl alt super hyper meta]

  def sentinel = key("!")

  # What must follow a report that is discarded.
  def next_keys = [key("x"), sentinel]

  def expect_all(cases)
    actual = driver.run_all(cases.transform_values(&:first))
    expected = cases.transform_values(&:last)
    wrong = expected.keys.reject { |label| actual[label] == expected[label] }
    expect(actual.slice(*wrong)).to eq(expected.slice(*wrong))
  end

  # allium:bounded-string-replies
  it "discards device answers in fragments without leaking command keys" do
    replies = {
      "OSC" => ["\e]11;rgb:", "한q\a"],
      "OSC with ST" => ["\e]52;c;dGVzdA==\e", "\\"],
      "DCS version" => ["\eP>|term q\e", "\\"],
      "DCS status" => ["\eP1$r0", "mq\e\\"],
      "DCS capabilities" => ["\eP0+r", "544e\e\\"],
      "graphics" => ["\e_Gi=1;", "OKq\e\\"]
    }
    expect_all(replies.transform_values { |head, tail| [[head, tail + "x!"], [[], next_keys]] })
  end

  it "resumes at a control key or a new escape after a cut-off response" do
    expect_all(
      "cut-off OSC" => [["\e]11;rgb:1\x03x!"], [[key("c", :ctrl), *next_keys]]],
      "cut-off OSC with Esc before Ctrl+C" => [["\e]0;title\e\x03x!"], [[key("c", :ctrl), *next_keys]]],
      "cut-off DCS" => [["\eP>|vendor\e[Ax!"], [[key(:up), *next_keys]]],
      "cut-off DCS with Esc before Ctrl+C" => [["\eP>|vendor\e\x03x!"], [[key("c", :ctrl), *next_keys]]],
      "long graphics response" => [["\e_Gi=1;#{"q" * 16_384}\e\\x!"], [next_keys]]
    )
  end

  # allium:string-shortcuts
  it "preserves Alt shortcuts and pasted control strings" do
    text = "\e]11;rgb:0/0/0\a\e_Gi=1;q\e\\"
    expect_all(
      "short OSC candidate" => [["\e]12x!"], [[key("]", :alt), key("1"), key("2"), *next_keys]]],
      "short DCS candidate" => [["\eP1+x!"], [[key("P", :shift, :alt), key("1"), key("+"), *next_keys]]],
      "Alt+]" => [["\e]x!"], [[key("]", :alt), *next_keys]]],
      "Alt+_" => [["\e_x!"], [[key("_", :alt), *next_keys]]],
      "Alt+P" => [["\ePx!"], [[key("P", :shift, :alt), *next_keys]]],
      "pasted" => [["\e[200~#{text}\e[201~x!"], [[paste(text), *next_keys]]]
    )
  end

  # allium:native-extended-key-integrity
  it "preserves the kind and modifiers of valid extended keys" do
    reports = {
      "\e[97u" => key("a"),
      "\e[13;1u" => key(:enter),
      "\e[13;2:2u" => key(:enter, :shift, kind: :repeat),
      "\e[97;5:3u" => key("a", :ctrl, kind: :release),
      "\e[27;1:3u" => key(:esc, kind: :release),
      "\e[13;1:3u" => key(:enter, kind: :release),
      "\e[9;2:3u" => key(:back_tab, :shift, kind: :release),
      "\e[54620u" => key("한"),
      "\e[128512u" => key("😀"),
      "\e[57414u" => key(:enter),
      "\e[57399u" => key("0"),
      "\e[97:65;2u" => key("A"),
      "\e[97:65:113;6:3;65u" => key("A", :ctrl, kind: :release),
      "\e[97::113;5:3u" => key("a", :ctrl, kind: :release),
      "\e[97:65:113;5:3u" => key("a", :ctrl, kind: :release),
      "\e[13;64:2u" => key(:enter, *every_modifier, kind: :repeat),
      "\e[13;256u" => key(:enter, *every_modifier),
      "\e[13;256:3u" => key(:enter, *every_modifier, kind: :release),
      "\e[1;5:3P" => key(:f1, :ctrl, kind: :release),
      "\e[1;5:3Q" => key(:f2, :ctrl, kind: :release),
      "\e[1;5:3S" => key(:f4, :ctrl, kind: :release),
      # An event type cannot occur in a cursor position report, so these are F3.
      "\e[1;5:2R" => key(:f3, :ctrl, kind: :repeat),
      "\e[1;5:3R" => key(:f3, :ctrl, kind: :release),
      # Optional fields left out.
      "\e[13u" => key(:enter),
      "\e[97;1:1u" => key("a"),
      "\e[97::113u" => key("a"),
      "\e[97;;97u" => key("a"),
      "\e[97;5;97:98u" => key("a", :ctrl),
      "\e[I" => { type: :focus_gained },
      "\e[O" => { type: :focus_lost },
      "\e[<0;5;3M" => mouse(:down, 4, 2),
      "\e[<0;5;3m" => mouse(:up, 4, 2),
      "\e[<4;5;3M" => mouse(:down, 4, 2, :shift),
      "\e[M #{[32 + 200, 32 + 150].pack("C*")}".b => mouse(:down, 199, 149),
      "\e[200~\e[13;256:3u\e[201~" => paste("\e[13;256:3u")
    }
    cases = reports.to_h do |report, event|
      [report.inspect, [[report.b + "!".b], [[event, sentinel]]]]
    end
    ["\e[5;10R", "\e[1;5R"].each do |report|
      cases["cursor position report #{report.inspect}"] = [["#{report}!"], [[sentinel]]]
    end
    burst = "\e[97;1:3u\e[I\e[<4;5;3M\e[200~\e[13u\e]0;t\a\e[201~\e[O\e[<0;5;3m\e[27;1:3u"
    cases["a mixed burst"] =
      [[burst, "\e", "\e[13;2u\x03!"],
       [[key("a", kind: :release), { type: :focus_gained }, mouse(:down, 4, 2, :shift),
         paste("\e[13u\e]0;t\a"), { type: :focus_lost }, mouse(:up, 4, 2), key(:esc, kind: :release)],
        [key(:esc)], [key(:enter, :shift), key("c", :ctrl), sentinel]]]

    expect_all(cases)
  end

  # allium:native-extended-key-integrity
  it "refuses invalid fields without inventing a press", :aggregate_failures do
    discarded = [
      "\e[999;5A",
      "\e[55296u", "\e[1114112u", "\e[4294967296u", "\e[;5u",
      "\e[13;0u", "\e[13;257u", "\e[13;257:3u", "\e[13;65536u",
      "\e[13;1:0u", "\e[13;1:4u", "\e[13;1:99u", "\e[13;1:256u",
      "\e[97;5:99u", "\e[3;1:99~", "\e[1;1:99A", "\e[99999999999999999999;5u",
      "\e[13;99999999999999999999u", "\e[13;#{"9" * 200}u", "\e[<0;70000;3M",
      "\e[27;5;97~",
      # Parameter or intermediate bytes that no field accepts: codepoint,
      # modifiers, event type and mouse coordinate.
      "\e[1<3u", "\e[13-u",
      "\e[13;-5u", "\e[13;<u", "\e[13;5<u",
      "\e[13;1:-1u", "\e[13;1:<u", "\e[13;1:3:3u",
      "\e[<0;-1;3M", "\e[<0;<;3M", "\e[<0;5:1;3M",
      # Alternate keys that are not scalar values, on text and named keys.
      "\e[97:55296;2u", "\e[97:1114112;2u", "\e[97:4294967296;2u", "\e[97:-1;2u",
      "\e[97::55296;5u", "\e[97::1114112;5u", "\e[13:55296;2u", "\e[13::1114112u",
      # Associated text that is not a list of scalar values.
      "\e[97;5;55296u", "\e[97;5;1114112u", "\e[97;5;65:55296u", "\e[97;5;4294967296u",
      "\e[97;5;-65u", "\e[13;2;55296u", "\e[13;1;1114112u"
    ]
    # The first byte in 0x40..0x7E ends a CSI (ECMA-48 5.4), so what follows it
    # is typed input of its own.
    cut_short = {
      "\e[abcu" => [key("b"), key("c"), key("u")],
      "\e[13;xu" => [key("u")],
      "\e[13;1:xu" => [key("u")],
      "\e[<0;x;3M" => [key(";"), key("3"), key("M", :shift)]
    }
    cases = discarded.to_h do |report|
      [report, [[report + "x!"], [next_keys]]]
    end
    cut_short.each { |report, typed| cases[report] = [["#{report}x!"], [typed + next_keys]] }
    cases["two invalid reports in a row"] = [["\e[13;257:3u\e[13;1:99ux!"], [next_keys]]
    cases["invalid report between keys"] = [["a\e[55296ux!"], [[key("a"), *next_keys]]]
    expect_all(cases)

    # Discarding the report, or reading it without a press, is safe.
    tolerated = {
      "\e[13;:3u" => key(:enter, kind: :release),
      "\e[;5:3A" => key(:up, :ctrl, kind: :release),
      "\e[<0;0;0M" => mouse(:down, 0, 0)
    }
    actual = driver.run_all(tolerated.keys.to_h { |report| [report, ["#{report}x!"]] })
    wrong = tolerated.reject { |report, safe| [next_keys, [safe, *next_keys]].include?(actual[report].first) }
    expect(actual.slice(*wrong.keys)).to eq(wrong.keys.to_h { |report| [report, [next_keys]] })
  end

  # allium:native-extended-key-integrity
  it "lets input resume after interrupted reports" do
    partials = [
      "\e[", "\eO", "\e[13;", "\e[97;5:", "\e[97:65", "\e[<", "\e[<0;5;", "\e[<0;1;2",
      "\e[<1u\e[13;2u\e[<", "\e[?997;"
    ]
    interrupters = {
      "Ctrl+C" => ["\x03", [key("c", :ctrl)]],
      "Up" => ["\e[A", [key(:up)]],
      "Hangul" => ["한", [key("한")]],
      "release" => ["\e[13;2:3u", [key(:enter, :shift, kind: :release)]],
      "paste" => ["\e[200~p\x03\e[201~", [paste("p\x03")]]
    }
    cases = {}
    partials.each do |partial|
      # A complete report inside the prefix is a key of its own.
      before = partial.include?("13;2u") ? [key(:enter, :shift)] : []
      interrupters.each do |name, (bytes, events)|
        expected = before + events + next_keys
        cases["#{partial.inspect} then #{name}"] = [["#{partial}#{bytes}x!"], [expected]]
        cases["#{partial.inspect} polled, then #{name}"] =
          [[partial, "#{bytes}x!"], [before, events + next_keys]]
      end
    end
    cases["control: a split report"] = [["\e[13;2", ":3u!"], [[], [key(:enter, :shift, kind: :release), sentinel]]]

    expect_all(cases)
  end

  # allium:native-extended-key-integrity
  it "drops an oversized report without leaking its body" do
    size = 65_536
    pasted = "1;" * (size / 2)
    cases = {
      "256-byte report" => [["\e[#{"0" * 251}13ux!"], [[key(:enter), *next_keys]]],
      "257-byte report" => [["\e[#{"0" * 252}13ux!"], [next_keys]],
      "long CSI u modifier" => [["\e[13;#{"1" * size}ux!"], [next_keys]],
      "long CSI u parameter list" => [["\e[13#{";1" * (size / 2)}ux!"], [next_keys]],
      "long SGR mouse" => [["\e[<0;#{"1" * size};3Mx!"], [next_keys]],
      "long report polled in parts" => [["\e[13;#{"1" * size}", "#{"1" * size}ux!"], [[], next_keys]],
      "long report interrupted" => [["\e[#{"1;" * (size / 2)}", "\x03x!"], [[], [key("c", :ctrl), *next_keys]]],
      "control: long paste" => [["\e[200~#{pasted}\e[201~x!"], [[paste(pasted), *next_keys]]]
    }
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)

    expect_all(cases)

    expect(Process.clock_gettime(Process::CLOCK_MONOTONIC) - started).to be < 20
  end
end
