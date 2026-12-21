# frozen_string_literal: true

RSpec.describe "Performance reports" do
  it "uses nearest-rank p95 and rejects incompatible baselines" do
    require_relative "../benchmark/profile"
    expect(Profile.percentile((1..20).to_a, 0.95)).to eq(19)
    row = { "p50_us" => 10, "p95_us" => 20, "output" => "abc" }
    current = { "runtime" => "test", "cases" => { "draw" => row } }
    expect(Profile.compare(current, current).fetch("draw")).to eq(1.0)
    expect { Profile.compare(current, current.merge("runtime" => "other")) }.to raise_error(ArgumentError)
    changed = { "draw" => row.merge("output" => "different") }
    expect { Profile.compare(current, current.merge("cases" => changed)) }.to raise_error(ArgumentError)
  end
end
