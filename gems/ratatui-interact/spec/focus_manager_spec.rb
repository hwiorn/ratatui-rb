# frozen_string_literal: true

require "spec_helper"

RSpec.describe Ratatui::Interact::FocusManager do
  subject(:focus) { described_class.new }

  it "focuses the first registered component" do
    focus.register(:a)
    expect(focus.current).to eq(:a)
    expect(focus.current_index).to eq(0)
  end

  it "ignores a duplicate registration" do
    focus.register(:a)
    focus.register(:a)
    expect(focus.length).to eq(1)
  end

  it "registers a list of components" do
    focus.register_all(%i[a b c])
    expect(focus.elements).to eq(%i[a b c])
  end

  it "moves the focus forward and wraps around" do
    focus.register_all(%i[a b])
    focus.focus_next
    expect(focus.current).to eq(:b)
    focus.focus_next
    expect(focus.current).to eq(:a)
  end

  it "moves the focus back and wraps around" do
    focus.register_all(%i[a b])
    focus.focus_previous
    expect(focus.current).to eq(:b)
    focus.focus_previous
    expect(focus.current).to eq(:a)
  end

  it "does not move the focus when nothing is registered" do
    focus.focus_next
    focus.focus_previous
    expect(focus.current).to be_nil
    expect(focus.has_focus?).to be(false)
  end

  it "focuses a registered component" do
    focus.register_all(%i[a b])
    expect(focus.focus(:b)).to be(true)
    expect(focus.current).to eq(:b)
  end

  it "keeps the focus when an unknown component is focused" do
    focus.register_all(%i[a b])
    focus.focus(:b)
    expect(focus.focus(:missing)).to be(false)
    expect(focus.current).to eq(:b)
  end

  it "focuses by index" do
    focus.register_all(%i[a b c])
    expect(focus.focus_index(2)).to be(true)
    expect(focus.current).to eq(:c)
    expect(focus.focus_index(9)).to be(false)
    expect(focus.current).to eq(:c)
  end

  it "focuses the first and the last component" do
    focus.register_all(%i[a b c])
    focus.focus_last
    expect(focus.current).to eq(:c)
    focus.focus_first
    expect(focus.current).to eq(:a)
  end

  it "drops the focus" do
    focus.register(:a)
    focus.unfocus
    expect(focus.current).to be_nil
    expect(focus.has_focus?).to be(false)
  end

  it "knows which component has the focus" do
    focus.register_all(%i[a b])
    expect(focus.focused?(:a)).to be(true)
    expect(focus.focused?(:b)).to be(false)
  end

  it "removes a component and keeps the focus on the same index" do
    focus.register_all(%i[a b c])
    focus.focus(:b)
    expect(focus.remove(:b)).to be(true)
    expect(focus.elements).to eq(%i[a c])
    expect(focus.current).to eq(:c)
  end

  it "moves the focus back when the last component is removed" do
    focus.register_all(%i[a b c])
    focus.focus(:c)
    focus.remove(:c)
    expect(focus.current).to eq(:b)
  end

  it "drops the focus when the last component is removed" do
    focus.register(:a)
    focus.remove(:a)
    expect(focus.current).to be_nil
    expect(focus.has_focus?).to be(false)
  end

  it "reports whether it removed a component" do
    focus.register(:a)
    expect(focus.remove(:missing)).to be(false)
  end

  it "clears the components" do
    focus.register_all(%i[a b])
    focus.clear
    expect(focus.empty?).to be(true)
    expect(focus.current).to be_nil
  end

  it "does not let the caller change the components" do
    focus.register(:a)
    focus.elements << :b
    expect(focus.length).to eq(1)
  end
end

# The third review of the extension gems found the identity of the components.
RSpec.describe "Ratatui::Interact::FocusManager identity" do
  # Two components with the same value.
  Component = Struct.new(:name)

  it "registers two components with the same value" do
    focus = Ratatui::Interact::FocusManager.new
    first = Component.new("a")
    second = Component.new("a")
    expect(focus.register(first)).to be(true)
    expect(focus.register(second)).to be(true)
    expect(focus.length).to eq(2)
  end

  it "gives the key to the component that has the focus" do
    focus = Ratatui::Interact::FocusManager.new
    first = Component.new("a")
    second = Component.new("a")
    focus.register(first)
    focus.register(second)
    focus.focus(second)
    expect(focus.current).to be(second)
    expect(focus.focused?(second)).to be(true)
    expect(focus.focused?(first)).to be(false)
  end

  it "removes one of two components with the same value" do
    focus = Ratatui::Interact::FocusManager.new
    first = Component.new("a")
    second = Component.new("a")
    focus.register(first)
    focus.register(second)
    expect(focus.remove(first)).to be(true)
    expect(focus.length).to eq(1)
    expect(focus.elements.first).to be(second)
  end
end
