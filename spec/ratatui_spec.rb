# frozen_string_literal: true

require "spec_helper"

RSpec.describe Ratatui do
  it "has a version number" do
    expect(Ratatui::VERSION).to match(/\A\d+\.\d+\.\d+/)
  end

  it "loads the native extension and reports a matching version" do
    expect(Ratatui.native_version).to eq(Ratatui::VERSION)
  end
end
