# frozen_string_literal: true

require "spec_helper"
require "open3"

# Drive the real event handlers of interactive examples with a scripted key
# sequence (RATATUI_RB_SCRIPT) and assert the rendered output reflects the
# input — verifying key -> handle -> state -> view end to end, headlessly.
RSpec.describe "example key input" do
  examples_dir = File.expand_path("../examples", __dir__)

  def render_with(path, script, cols: 60, rows: 12)
    output, status = Open3.capture2e(
      {
        "RATATUI_RB_SCRIPT" => script,
        "RATATUI_RB_SMOKE_COLS" => cols.to_s,
        "RATATUI_RB_SMOKE_ROWS" => rows.to_s,
      },
      RbConfig.ruby, path
    )
    raise "#{path} failed:\n#{output}" unless status.success?

    output
  end

  it "moves the List selection on j/k" do
    path = File.join(examples_dir, "widgets/list.rb")
    expect(render_with(path, "")).to include("> Item 1")
    expect(render_with(path, "j,j")).to include("> Item 3")
  end

  it "moves the Table selection down" do
    path = File.join(examples_dir, "apps/table.rb")
    expect(render_with(path, "down,down")).not_to eq(render_with(path, ""))
  end

  it "switches Tabs content on right-arrow" do
    path = File.join(examples_dir, "widgets/tabs.rb")
    expect(render_with(path, "")).to include("Great terminal interfaces")
    expect(render_with(path, "l")).to include("we don't just render widgets")
  end

  it "toggles the popup with 'p'" do
    path = File.join(examples_dir, "apps/popup.rb")
    expect(render_with(path, "", rows: 20)).not_to include("Popup")
    expect(render_with(path, "p", rows: 20)).to include("Lorem ipsum")
  end

  it "types text into the input form" do
    path = File.join(examples_dir, "apps/user_input.rb")
    expect(render_with(path, "e,h,i")).to include("hi")
  end

  it "switches the constraints demo tab" do
    path = File.join(examples_dir, "apps/constraints.rb")
    expect(render_with(path, "l")).not_to eq(render_with(path, ""))
  end

  it "draws points from mouse down/drag in mouse_drawing" do
    path = File.join(examples_dir, "apps/mouse_drawing.rb")
    expect(render_with(path, "")).not_to include("█")
    drawn = render_with(path, "m:down:5:5,m:drag:6:5,m:drag:7:5")
    expect(drawn).to include("███")
  end

  it "increments the tutorial counter on right-arrow" do
    path = File.join(examples_dir, "tutorials/counter.rb")
    expect(render_with(path, "right,right,right")).to include("Value: 3")
  end

  it "saves a key/value pair in the json_editor tutorial" do
    path = File.join(examples_dir, "tutorials/json_editor.rb")
    saved = render_with(path, "e,n,a,m,e,enter,B,o,b,enter", rows: 20)
    expect(saved).to include("name").and include("Bob")
  end

  it "records a split in the stopwatch tutorial" do
    path = File.join(examples_dir, "tutorials/stopwatch.rb")
    expect(render_with(path, "space,space", rows: 14)).to include("#01")
  end
end
