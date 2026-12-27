# frozen_string_literal: true

require_relative "ratatui/version"

# Ruby bindings for the ratatui terminal UI library.
#
# The native extension defines the bulk of this module's methods and nested
# classes; pure-Ruby conveniences are layered on top from this file.
module Ratatui
  # What ImageData.fit returns, without setters: a Struct, because Data needs
  # Ruby 3.2. The extension adds fit and ImageData::Error to this class, so it is
  # defined before the extension is loaded.
  ImageData = Struct.new(:data, :mime_type, :width, :height, :original_width, :original_height, :resized) do
    undef_method :[]=, *members.map { |name| :"#{name}=" }
    alias_method :resized?, :resized
  end
end

require "ratatui/ratatui_rb"

class Ratatui::Terminal
  # Run a terminal application in a separate process. Unlike an in-process
  # ensure, the parent can restore the tty even if the child receives SIGKILL.
  def self.supervise(executable, *arguments)
    raise NotImplementedError, "terminal supervision requires Unix" unless respond_to?(:recover_screen, true)

    require "io/console"
    console = IO.console or raise IOError, "no controlling terminal"
    saved = console.console_mode
    echo = console.echo?
    # A deferred interrupt must not restore the tty while the child still owns it.
    Thread.handle_interrupt(Exception => :never) do
      pid = Process.spawn([executable, executable], *arguments)
      begin
        _, status = Process.wait2(pid)
        status
      ensure
        perturbed = begin
          console.echo? != echo
        rescue SystemCallError
          true
        end
        begin
          recover_screen if !status&.success? || perturbed
        ensure
          console.console_mode = saved
        end
      end
    end
  end
end
