# frozen_string_literal: true

require "json"
require "open3"

# Writes THIRD_PARTY_LICENSES: the notices of what the native gems contain
# besides this gem's own code. Run it after Cargo.lock changes:
#
#   ruby script/third_party_licenses.rb
module ThirdPartyLicenses
  FILE = "THIRD_PARTY_LICENSES"
  MANIFEST = "ext/ratatui_rb/Cargo.toml"
  # The Rust targets of the native gems (.github/workflows/native.yml).
  TARGETS = %w[
    x86_64-unknown-linux-gnu aarch64-unknown-linux-gnu
    x86_64-unknown-linux-musl aarch64-unknown-linux-musl
    armv7-unknown-linux-gnueabihf
    aarch64-apple-darwin x86_64-apple-darwin
    x86_64-pc-windows-gnu aarch64-pc-windows-gnullvm
  ].freeze
  NOTICE_FILE = /\A(licen[cs]e|copying|copyright|notice|unlicense)/i
  # Crates published without a licence file take the texts of a crate that
  # comes from the same repository.
  BORROWED = { "windows-link" => "windows-sys", "winapi-x86_64-pc-windows-gnu" => "winapi" }.freeze

  PI = <<~TEXT
    MIT License

    Copyright (c) 2026 Earendil Inc.

    Permission is hereby granted, free of charge, to any person obtaining a copy
    of this software and associated documentation files (the "Software"), to deal
    in the Software without restriction, including without limitation the rights
    to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
    copies of the Software, and to permit persons to whom the Software is
    furnished to do so, subject to the following conditions:

    The above copyright notice and this permission notice shall be included in all
    copies or substantial portions of the Software.

    THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
    IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
    FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
    AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
    LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
    OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
    SOFTWARE.
  TEXT

  # The standard library ships no licence file with the compiler's minimal
  # install, so the MIT text its repository publishes is kept here.
  RUST = <<~TEXT
    Copyright (c) The Rust Project Contributors

    Permission is hereby granted, free of charge, to any
    person obtaining a copy of this software and associated
    documentation files (the "Software"), to deal in the
    Software without restriction, including without
    limitation the rights to use, copy, modify, merge,
    publish, distribute, sublicense, and/or sell copies of
    the Software, and to permit persons to whom the Software
    is furnished to do so, subject to the following
    conditions:

    The above copyright notice and this permission notice
    shall be included in all copies or substantial portions
    of the Software.

    THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF
    ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED
    TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A
    PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT
    SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY
    CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION
    OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR
    IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER
    DEALINGS IN THE SOFTWARE.
  TEXT

  def self.cargo(*arguments, manifest: MANIFEST)
    output, status = Open3.capture2("cargo", *arguments, "--locked", "--manifest-path", manifest)
    raise "cargo #{arguments.first} failed" unless status.success?

    output
  end

  # The name and version of every crate compiled into the extension on any
  # target. Build scripts, procedural macros and test dependencies only run
  # while the extension is built.
  def self.linked(manifest: MANIFEST)
    crates = TARGETS.flat_map do |target|
      cargo("tree", "--target", target, "--edges", "normal,no-proc-macro", "--prefix", "none", "--format", "{p}", manifest: manifest)
        .scan(/^(\S+) v(\S+)/)
    end
    crates.uniq.reject { |name, _| %w[ratatui_rb ratatui_image_rb ratatui_tachyonfx].include?(name) }.sort
  end

  def self.texts(package)
    if %w[base64-simd vsimd].include?(package.fetch("name"))
      return [normalize(File.join(__dir__, "license-texts/Nugine-simd-MIT.txt"))]
    end
    if package.fetch("name") == "quantette"
      return %w[LICENSE-MIT LICENSE-APACHE].map { |name| normalize(File.join(__dir__, "license-texts/quantette-#{name}.txt")) }
    end
    directory = File.dirname(package.fetch("manifest_path"))
    names = Dir.children(directory).grep(NOTICE_FILE)
    names |= [package["license_file"]].compact
    names.sort.map { |name| File.join(directory, name) }.select { |path| File.file?(path) }.map { |path| normalize(path) }
  end

  def self.normalize(path)
    text = File.read(path, mode: "rb").force_encoding(Encoding::UTF_8)
    raise "#{path} is not UTF-8" unless text.valid_encoding?

    "#{text.delete_prefix("\uFEFF").gsub("\r\n", "\n").rstrip}\n"
  end

  def self.render(manifest: MANIFEST, project: "ratatui-rb", include_pi: true)
    packages = JSON.parse(cargo("metadata", "--format-version", "1", manifest: manifest)).fetch("packages")
    by_crate = packages.to_h { |package| [package.values_at("name", "version"), package] }
    numbers = {}
    cite = ->(texts) { texts.map { |text| "[#{numbers[text] ||= numbers.size + 1}]" }.join(" ") }
    crates = linked(manifest: manifest).map do |name, version|
      package = by_crate.fetch([name, version])
      texts = texts(package)
      texts = borrowed(name, packages) if texts.empty?
      licence = package.fetch("license") || "see the texts"
      "#{name} #{version}\n  licence: #{licence}\n  texts: #{cite.call(texts)}\n"
    end
    others = []
    others << "Pi, whose image resizing ext/ratatui_rb/src/image_data.rs adapts\n  licence: MIT\n  texts: #{cite.call([PI])}\n" if include_pi
    others << "The Rust standard library\n  licence: MIT OR Apache-2.0\n  texts: #{cite.call([RUST])}\n"
    document(crates, others, numbers, project: project)
  end

  def self.borrowed(name, packages)
    lender = BORROWED.fetch(name) { raise "#{name} ships no licence file" }
    texts = packages.select { |package| package["name"] == lender }
      .sort_by { |package| Gem::Version.new(package.fetch("version")) }
      .map { |package| texts(package) }.reverse.find(&:any?)
    texts || raise("#{lender} ships no licence file for #{name}")
  end

  def self.document(crates, others, numbers, project: "ratatui-rb")
    <<~HEADER + crates.join("\n") + "\n== Other code ==\n\n" + others.join("\n") + "\n== Texts ==\n" +
      Third-party notices for #{project}

      #{project} is under the MIT License (see LICENSE). The native gems also hold
      compiled code of the projects below, each under its own licence. Where a
      project offers a choice of licences, any one of them may be chosen. A crate
      may be listed here and be part of some platforms' gems only.

      script/third_party_licenses.rb made this file. Do not edit it.

      == Crates ==

    HEADER
      numbers.map { |text, number| "\n---- [#{number}] ----\n\n#{text}" }.join
  end

  def self.write
    File.write(FILE, render)
  end
end

ThirdPartyLicenses.write if $PROGRAM_NAME == __FILE__
