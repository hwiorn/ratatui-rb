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
