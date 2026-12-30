# frozen_string_literal: true

require "spec_helper"

RSpec.describe Ratatui::Interact::Router do
  subject(:router) { described_class.new }

  let(:component) do
    Class.new do
      attr_reader :keys, :mice

      def initialize
        @keys = []
        @mice = []
      end

      def handle_key(event)
        @keys << event
        true
      end

      def handle_mouse(event)
        @mice << event
        true
      end
    end.new
  end

  it "sends a key event to the focused component" do
    router.focus.register(component)
    expect(router.handle({ type: :key, key: "a" })).to be(true)
    expect(component.keys.length).to eq(1)
  end

  it "ignores a key event when nothing has the focus" do
    expect(router.handle({ type: :key, key: "a" })).to be(false)
  end

  it "sends a mouse event to the component under the cursor" do
    router.mouse.add(component, Ratatui::Rect.new(0, 0, 4, 2))
    event = { type: :mouse, action: :down, button: :left, column: 1, row: 1, modifiers: [] }
    expect(router.handle(event)).to be(true)
    expect(component.mice.length).to eq(1)
  end

  it "ignores an event of another type" do
    expect(router.handle({ type: :resize, width: 80, height: 24 })).to be(false)
  end
end

# The review of the extension gems found that the router needs its own parts.
RSpec.describe "Ratatui::Interact::Router loading" do
  it "can be required on its own" do
    script = "require \"ratatui/interact/router\"; " \
             "print Ratatui::Interact::Router.new.focus.class"
    output = `ruby -I ../../lib -e '#{script}' 2>&1`
    expect(output).to include("FocusManager")
  end
end
