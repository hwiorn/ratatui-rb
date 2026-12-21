# frozen_string_literal: true

require "spec_helper"
require "open3"

# Every ported example must load and render one headless frame without error.
# Each example honours RATATUI_RB_SMOKE by drawing a single frame into a test
# backend and exiting (see examples/example_helper.rb).
RSpec.describe "ratatui examples" do
  examples_dir = File.expand_path("../examples", __dir__)
  example_files = Dir[File.join(examples_dir, "**", "*.rb")]
                  .reject { |path| File.basename(path) == "example_helper.rb" }
                  .sort

  it "finds the ported examples" do
    expect(example_files).not_to be_empty
  end

  example_files.each do |path|
    rel = path.sub("#{examples_dir}/", "")

    it "renders #{rel} headlessly with visible content" do
      output, status = Open3.capture2e(
        { "RATATUI_RB_SMOKE" => "1", "RATATUI_RB_SMOKE_DUMP" => "1" },
        RbConfig.ruby, path
      )
      expect(status.success?).to(be(true), "#{rel} failed:\n#{output}")
      # The dump must contain real rendered content, not just blanks/whitespace.
      printable = output.gsub(/[\s│┌┐└┘├┤┬┴┼─╭╮╰╯═║]/, "")
      expect(printable.length).to(be > 5, "#{rel} rendered no visible content:\n#{output}")
    end
  end
end
