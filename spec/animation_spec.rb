# frozen_string_literal: true

require "spec_helper"
require "open3"

# Examples that animate without any input must advance between frames. This
# renders two frames (with a tick in between) headlessly and asserts the output
# actually changes — which catches a frozen animation loop.
RSpec.describe "animated examples" do
  examples_dir = File.expand_path("../examples", __dir__)
  animated = %w[
    widgets/sparkline.rb
    apps/colors_rgb.rb
    apps/chart.rb
    apps/canvas.rb
  ]

  animated.each do |rel|
    it "advances #{rel} between frames" do
      path = File.join(examples_dir, rel)
      output, status = Open3.capture2e(
        {
          "RATATUI_RB_SMOKE" => "1",
          "RATATUI_RB_SMOKE_DUMP" => "1",
          "RATATUI_RB_SMOKE_FRAMES" => "2",
        },
        RbConfig.ruby, path
      )
      expect(status.success?).to(be(true), "#{rel} failed:\n#{output}")
      frames = output.split("\n---FRAME---\n")
      expect(frames.length).to(eq(2), "#{rel} did not emit two frames:\n#{output}")
      expect(frames[0]).not_to(eq(frames[1]), "#{rel} did not animate (frames identical)")
    end
  end
end
