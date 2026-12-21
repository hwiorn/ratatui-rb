# frozen_string_literal: true

require "fileutils"
require "rubygems/package"
require "tmpdir"

module Native
  ABIS = %w[3.1 3.2 3.3 3.4 4.0].freeze
  PLATFORMS = %w[x86_64-linux-gnu aarch64-linux-gnu arm64-darwin x86_64-darwin x64-mingw-ucrt].freeze

  def self.split(platform)
    abort "unexpected platform: #{RUBY_PLATFORM}" unless PLATFORMS.include?(platform) &&
      Gem::Platform.new(platform) === Gem::Platform.local
    abi = RUBY_VERSION[/\A\d+\.\d+/]
    abort "unsupported Ruby" unless ABIS.include?(abi)
    name = "ratatui_rb.#{RbConfig::CONFIG.fetch('DLEXT')}"
    binary = "lib/ratatui/#{name}"
    FileUtils.mkdir_p(["symbols", "native/#{abi}"])
    if platform.end_with?("darwin")
      debug = "target/release/libratatui_rb.dylib.dSYM"
      FileUtils.cp_r(debug, "symbols")
      system("strip", "-S", binary, exception: true)
      uuids = IO.popen(["dwarfdump", "--uuid", binary, debug], &:read).scan(/UUID: (\S+)/)
      abort "dSYM UUID mismatch" unless uuids.size == 2 && uuids.uniq.size == 1
    else
      debug = "symbols/#{name}.debug"
      system("objcopy", "--only-keep-debug", binary, debug, exception: true)
      system("objcopy", "--strip-debug", "--add-gnu-debuglink=#{debug}", binary, exception: true)
      abort "missing debug sections" unless IO.popen(["objdump", "-h", debug], &:read).include?(".debug_info")
    end
    FileUtils.cp(binary, "native/#{abi}/#{name}")
  end

  def self.package(platform, root)
    raise ArgumentError, "unsupported platform" unless PLATFORMS.include?(platform)
    ext = platform.end_with?("darwin") ? "bundle" : "so"
    files = ABIS.map do |abi|
      file = File.expand_path("#{root}/#{abi}/ratatui_rb.#{ext}")
      raise ArgumentError, "missing #{file}" unless File.size?(file)
      file
    end
    spec = Gem::Specification.load("ratatui-rb.gemspec")
    spec.platform = platform
    spec.required_ruby_version = [">= 3.1", "< 4.1"]
    spec.extensions = []
    spec.dependencies.clear
    spec.files = spec.files.grep(%r{\A(lib/|sig/|docs/|README.md|LICENSE)})
    output = Dir.pwd
    Dir.mktmpdir do |stage|
      spec.files.each do |file|
        FileUtils.mkdir_p(File.dirname("#{stage}/#{file}"))
        FileUtils.cp(file, "#{stage}/#{file}")
      end
      ABIS.zip(files).each do |abi, file|
        path = "lib/ratatui/#{abi}/#{File.basename(file)}"
        FileUtils.mkdir_p(File.dirname("#{stage}/#{path}"))
        FileUtils.cp(file, "#{stage}/#{path}")
        spec.files << path
      end
      Dir.chdir(stage) do
        loader = "lib/ratatui/ratatui_rb.rb"
        File.write(loader, 'require_relative "#{RUBY_VERSION.split(".").first(2).join(".")}/ratatui_rb"' + "\n")
        spec.files << loader
        FileUtils.mv(Gem::Package.build(spec, false, true), output)
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  case ARGV.fetch(0)
  when "split" then Native.split(ARGV.fetch(1))
  when "package" then Native.package(ARGV.fetch(1), "native")
  else abort "expected split or package"
  end
end
