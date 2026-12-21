# frozen_string_literal: true

require "spec_helper"
require "open3"

RSpec.describe "Source gem release" do
  it "runs the README headless example against the extension" do
    example = File.read("README.md")[/## Headless example\s+```ruby\n(.*?)```/m, 1]
    expect(example).not_to be_nil
    output, status = Open3.capture2e(RbConfig.ruby, "-Ilib", "-e", example)
    expect(status.success?).to be(true), output
    expect(output.strip).to eq("Hello")
  end

  it "links the packaged documentation and includes native build inputs" do
    spec = Gem::Specification.load("ratatui-rb.gemspec")
    expect(spec.metadata["documentation_uri"]).to eq("#{spec.homepage}/tree/main/docs")
    expect(spec.files).to include("Cargo.lock", "Cargo.toml", "ext/ratatui_rb/src/lib.rs",
                                  "ext/ratatui_rb/Cargo.toml", *spec.extensions, "LICENSE")
  end
end
