# frozen_string_literal: true

require "spec_helper"

RSpec.describe "element style inputs" do
  it "allocates only the result for named and hex colors" do
    style = Ratatui::Style.new
    [:red, "#123456"].each do |color|
      10.times { style.fg(color) }
      before = GC.stat(:total_allocated_objects)
      100.times { style.fg(color) }
      expect(GC.stat(:total_allocated_objects) - before).to be < 150
    end
  end

  it "preserves color coercion and type errors" do
    style = Ratatui::Style.new
    color = Ratatui::Color.rgb(18, 52, 86)
    string = Object.new
    def string.to_str
      "#123456"
    end
    expect(style.bg(string)).to eq(style.bg(color))
    expect(style.fg("#123456")).to eq(style.fg(color))
    expect { style.fg(Object.new) }.to raise_error(TypeError)
    expect { style.bg(:unknown) }.to raise_error(ArgumentError)
  end
end
