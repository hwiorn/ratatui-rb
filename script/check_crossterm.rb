# frozen_string_literal: true

require "digest"
require "fileutils"
require "net/http"
require "open3"
require "rubygems/package"
require "stringio"
require "tmpdir"
require "uri"
require "zlib"

# Checks that crates/crossterm is the published crossterm with exactly the
# changes in its ratatui-rb.patch:
#
#   ruby script/check_crossterm.rb          # compare
#   ruby script/check_crossterm.rb --write  # after changing the crate
module CrosstermCheck
  VERSION = "0.29.0"
  # What Cargo.lock held for the published crate.
  CHECKSUM = "d8b9f2e4c67f833b660cdb0a3523065869fb35570177239812ed4c905aeff87b"
  ADDRESS = "https://static.crates.io/crates/crossterm/crossterm-#{VERSION}.crate"
  ROOT = File.expand_path("..", __dir__)
  CRATE = File.join(ROOT, "crates/crossterm")
  PATCH = File.join(CRATE, "ratatui-rb.patch")
  # What the gem carries of the published crate.
  PARTS = %w[Cargo.toml LICENSE src].freeze
  # The files of the folder that are this gem's own.
  NOTES = %w[RATATUI_RB.md ratatui-rb.patch].freeze
  # The caller's git settings must not change how the diff reads.
  GIT_ENV = { "GIT_CONFIG_GLOBAL" => File::NULL, "GIT_CONFIG_NOSYSTEM" => "1" }.freeze
  GIT_DIFF = %w[git diff --no-index --no-color --no-ext-diff --no-textconv --no-renames
                --full-index --diff-algorithm=myers --no-prefix --].freeze

  # The bytes of the published crate, from cargo's cache or from crates.io.
  def self.published
    home = ENV.fetch("CARGO_HOME") { File.join(Dir.home, ".cargo") }
    cached = Dir.glob("registry/cache/*/crossterm-#{VERSION}.crate", base: home).first
    bytes = cached ? File.binread(File.join(home, cached)) : download
    found = Digest::SHA256.hexdigest(bytes)
    raise "crossterm #{VERSION} has checksum #{found}, not #{CHECKSUM}" unless found == CHECKSUM

    bytes
  end

  def self.download
    response = Net::HTTP.get_response(URI(ADDRESS))
    raise "#{ADDRESS} answered #{response.code}" unless response.is_a?(Net::HTTPOK)

    response.body
  end

  # Writes the carried parts of the published crate under `directory` and returns
  # their names.
  def self.unpack(bytes, directory)
    prefix = "crossterm-#{VERSION}/"
    names = []
    Gem::Package::TarReader.new(Zlib::GzipReader.new(StringIO.new(bytes))) do |tar|
      tar.each do |entry|
        name = entry.full_name.delete_prefix(prefix)
        next unless entry.file? && PARTS.include?(name.split("/").first)

        path = File.join(directory, name)
        FileUtils.mkdir_p(File.dirname(path))
        File.binwrite(path, entry.read)
        names << name
      end
    end
    names
  end

  # The files under `folder` that are neither among `published` nor this gem's
  # own: the diff does not look at them, or would take them in as a change.
  def self.strays(folder, published)
    files = Dir.glob("**/*", File::FNM_DOTMATCH, base: folder).select { |name| File.file?(File.join(folder, name)) }
    (files - published - NOTES).sort
  end

  # The changes from the published crate to the carried one, as a patch that
  # `git apply` takes in the published crate's folder.
  def self.changes
    Dir.mktmpdir do |directory|
      names = unpack(published, File.join(directory, "a"))
      extra = strays(CRATE, names)
      raise "crates/crossterm has files that crossterm #{VERSION} does not: #{extra.join(', ')}" unless extra.empty?

      FileUtils.mkdir(File.join(directory, "b"))
      PARTS.each { |part| FileUtils.cp_r(File.join(CRATE, part), File.join(directory, "b", part)) }
      output, errors, status = Open3.capture3(GIT_ENV, *GIT_DIFF, "a", "b", chdir: directory, binmode: true)
      # 1 says that the two differ.
      raise "git diff failed: #{errors}" unless [0, 1].include?(status.exitstatus)

      output
    end
  end

  def self.run(arguments)
    if arguments == ["--write"]
      File.binwrite(PATCH, changes)
    elsif !arguments.empty?
      abort "usage: ruby script/check_crossterm.rb [--write]"
    elsif changes != File.binread(PATCH)
      abort "crates/crossterm differs from crossterm #{VERSION} by more or less than ratatui-rb.patch says"
    else
      puts "crates/crossterm is crossterm #{VERSION} with ratatui-rb.patch"
    end
  end
end

CrosstermCheck.run(ARGV) if $PROGRAM_NAME == __FILE__
