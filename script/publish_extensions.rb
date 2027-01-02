# frozen_string_literal: true

require "fileutils"
require_relative "extension_native"
require_relative "publish"

# Packs and publishes the extension gems: a source gem for each, and the
# verified binaries of the native ones.
module ExtensionPublisher
  GEMS = File.expand_path("../gems", __dir__)

  def self.versions
    Dir["#{GEMS}/*/*.gemspec"].sort.to_h do |path|
      spec = Gem::Specification.load(path)
      [spec.name, spec.version.to_s]
    end
  end

  # A source gem follows its binaries, so no platform has to compile meanwhile.
  # Without binaries the native gems are left out.
  def self.files(versions, native:)
    versions.flat_map do |name, version|
      compiled = ExtensionNative::NAMES.include?(name.delete_prefix("ratatui-"))
      next [] if compiled && !native

      platforms = compiled ? Native::PLATFORMS : []
      platforms.map { |platform| "#{name}-#{version}-#{platform}.gem" } + ["#{name}-#{version}.gem"]
    end
  end

  def self.source?(file)
    file.match?(/-\d+\.\d+\.\d+\.gem\z/)
  end

  # Whether a directory has verified binaries.
  def self.native?(directory)
    Dir["#{directory}/*.gem"].any? { |file| !source?(file) }
  end

  def self.pending(files, sums, remote)
    raise "unexpected package set" unless [Dir["*.gem"].sort, sums.keys.sort].all?(files.sort)

    files.reject do |file|
      digest = Digest::SHA256.file(file).hexdigest
      raise "checksum mismatch: #{file}" unless sums.fetch(file) == digest
      next false unless remote.key?(file)
      raise "RubyGems conflict: #{file}" unless source?(file) || remote.fetch(file) == digest

      puts "already published: #{file}"
      true
    end
  end

  # Adds the source gems to the binaries in `directory` and lists all sums.
  def self.prepare(directory, tag)
    native_versions = versions.values_at(*ExtensionNative::NAMES.map { |name| "ratatui-#{name}" }).uniq
    raise "tag does not match the native gems: #{tag}" unless native_versions.map { |v| "optional-native-v#{v}" } == [tag]

    FileUtils.mkdir_p(directory)
    output = File.expand_path(directory)
    wanted = files(versions, native: native?(output))
    missing = wanted.reject { |file| source?(file) || File.file?("#{output}/#{file}") }
    raise "missing binaries: #{missing.join(", ")}" if missing.any?

    wanted.select { |file| source?(file) }.each do |file|
      name = file[/\A(.+)-[^-]+\.gem\z/, 1]
      system("gem", "build", "#{name}.gemspec", "--strict", "--output", "#{output}/#{file}",
             chdir: "#{GEMS}/#{name}", exception: true)
    end
    sums = wanted.map { |file| "#{Digest::SHA256.file("#{output}/#{file}").hexdigest}  #{file}\n" }
    File.write("#{output}/SHA256SUMS", sums.join)
  end

  def self.publish
    remote = versions.keys.map { |name| Publisher.remote(name) }.reduce({}, :merge)
    pending(files(versions, native: native?(".")), Publisher.sums, remote).each { |file| Publisher.push(file) }
  end
end

if $PROGRAM_NAME == __FILE__
  case ARGV
  in ["prepare", directory, tag] then ExtensionPublisher.prepare(directory, tag)
  in ["publish"] then ExtensionPublisher.publish
  else abort "expected prepare DIRECTORY TAG or publish"
  end
end
