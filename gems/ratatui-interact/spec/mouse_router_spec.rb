# frozen_string_literal: true

require "spec_helper"

RSpec.describe Ratatui::Interact::MouseRouter do
  subject(:router) { described_class.new }

  let(:area) { Ratatui::Rect.new(0, 0, 4, 2) }

  # A component that records the mouse events it gets.
  let(:component) do
    Class.new do
      attr_reader :events

      def initialize
        @events = []
      end

      def handle_mouse(event)
        @events << event
        true
      end
    end.new
  end

  def mouse(action, column, row)
    { type: :mouse, action: action, button: :left, column: column, row: row, modifiers: [] }
  end

  it "sends the event to the component under the cursor" do
    router.add(component, area)
    expect(router.handle(mouse(:down, 1, 1))).to be(true)
    expect(component.events.length).to eq(1)
  end

  it "ignores an event outside of the areas" do
    router.add(component, area)
    expect(router.handle(mouse(:down, 9, 9))).to be(false)
    expect(component.events).to be_empty
  end

  it "keeps sending the drag to the component that took the press" do
    router.add(component, area)
    router.handle(mouse(:down, 1, 1))
    router.handle(mouse(:drag, 9, 9))
    expect(component.events.length).to eq(2)
    expect(component.events.last[:action]).to eq(:drag)
  end

  it "releases the capture after the release" do
    router.add(component, area)
    router.handle(mouse(:down, 1, 1))
    router.handle(mouse(:up, 1, 1))
    expect(router.handle(mouse(:drag, 9, 9))).to be(false)
  end

  it "sends the event to the component that is on top" do
    bottom = Class.new do
      def handle_mouse(_event)
        false
      end
    end.new
    router.add(bottom, Ratatui::Rect.new(0, 0, 4, 2))
    router.add(component, area)
    router.handle(mouse(:down, 1, 1))
    expect(component.events.length).to eq(1)
  end

  it "skips a component that has no mouse handler" do
    plain = Object.new
    router.add(plain, area)
    expect(router.handle(mouse(:down, 1, 1))).to be(false)
  end
end
