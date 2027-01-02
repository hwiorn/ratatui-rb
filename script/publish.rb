# frozen_string_literal: true

require "digest"
require "json"
require "net/http"
require_relative "native"

module Publisher
  def self.names(version)
    ["ratatui-rb-#{version}.gem"] + Native::PLATFORMS.map { |platform| "ratatui-rb-#{version}-#{platform}.gem" }
  end

  # The published files of a gem with their checksums.
  def self.remote(gem)
    response = Net::HTTP.get_response(URI("https://rubygems.org/api/v1/versions/#{gem}.json"))
    response.value
    JSON.parse(response.body).to_h do |entry|
      suffix = entry.fetch("platform") == "ruby" ? "" : "-#{entry.fetch('platform')}"
      ["#{gem}-#{entry.fetch('number')}#{suffix}.gem", entry.fetch("sha")]
    end
  end

  def self.sums
    File.readlines("SHA256SUMS", chomp: true).to_h { |line| line.split("  ", 2).reverse }
  end

  def self.push(file)
    system("gem", "push", file, "--host", "https://rubygems.org", exception: true)
  end

  def self.pending(version, sums, remote)
    files = names(version)
    abort "unexpected package set" unless Dir["*.gem"].sort == files.sort
    files.reject do |file|
      digest = Digest::SHA256.file(file).hexdigest
      raise "checksum mismatch: #{file}" unless sums.fetch(file) == digest
      next false unless remote.key?(file)
      raise "RubyGems conflict: #{file}" unless remote.fetch(file) == digest

      true
    end
  end
end

if $PROGRAM_NAME == __FILE__
  version = ENV.fetch("GITHUB_REF_NAME").delete_prefix("v")
  abort "invalid release version" unless version.match?(/\A\d+\.\d+\.\d+\z/)
  Publisher.pending(version, Publisher.sums, Publisher.remote("ratatui-rb")).each { |file| Publisher.push(file) }
end
