# frozen_string_literal: true

require "spec_helper"

RSpec.describe Ratatui::Events do
  it "exposes poll and read" do
    expect(described_class).to respond_to(:poll)
    expect(described_class).to respond_to(:read)
  end

  it "polls without blocking, yielding a boolean (or raising on a non-tty)" do
    result =
      begin
        described_class.poll(0)
      rescue RuntimeError
        :no_tty
      end
    expect([true, false, :no_tty]).to include(result)
  end
end
