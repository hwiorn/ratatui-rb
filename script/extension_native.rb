# frozen_string_literal: true

require_relative "native"

# Optional extensions reuse the core platform/ABI policy, not its gem payload.
module ExtensionNative
  NAMES = %w[image tachyonfx].freeze

  def self.binary_name(name)
    raise ArgumentError, "unsupported extension" unless NAMES.include?(name)

    name == "image" ? "ratatui_image_rb" : "ratatui_tachyonfx"
  end

  def self.split(name, platform)
    binary = binary_name(name)
    library = binary
    target = ENV["CARGO_BUILD_TARGET"].to_s
    debug_root = ["ext/ratatui_#{name}/target", (target unless target.empty?), "release"].compact.join("/")
    Native.split(platform, binary_name: binary, library_name: library, debug_root: debug_root)
  end

  def self.package(name, platform, root)
    binary = binary_name(name)
    versions = Native.abis(platform)
    ext = platform.end_with?("darwin") ? "bundle" : "so"
    files = versions.map do |abi|
      file = File.expand_path("#{root}/#{abi}/#{binary}.#{ext}")
      raise ArgumentError, "missing #{file}" unless File.size?(file)

      file
    end
    spec = Gem::Specification.load("ratatui-#{name}.gemspec")
    raise ArgumentError, "invalid gem specification" unless spec

    spec.platform = platform
    spec.required_ruby_version = [">= #{versions.first}", "< #{versions.last.succ}"]
    spec.extensions = []
    spec.dependencies.delete_if { |dependency| dependency.name == "rb_sys" }
    spec.files = spec.files.grep(%r{\A(?:lib/|sig/|README\.md\z|LICENSE\z|THIRD_PARTY_LICENSES\z)})
      .reject { |file| file.end_with?(".so", ".bundle") }
    output = Dir.pwd
    result = nil
    Dir.mktmpdir do |stage|
      spec.files.each do |file|
        FileUtils.mkdir_p(File.dirname(File.join(stage, file)))
        FileUtils.cp(file, File.join(stage, file))
      end
      versions.zip(files).each do |abi, file|
        path = "lib/ratatui/#{abi}/#{File.basename(file)}"
        FileUtils.mkdir_p(File.dirname(File.join(stage, path)))
        FileUtils.cp(file, File.join(stage, path))
        spec.files << path
      end
      loader = "lib/ratatui/#{binary}.rb"
      File.write(File.join(stage, loader), 'require_relative "#{RUBY_VERSION.split(".").first(2).join(".")}/' + binary + '"' + "\n")
      spec.files << loader
      Dir.chdir(stage) do
        file = Gem::Package.build(spec, false, true)
        result = File.join(output, file)
        FileUtils.mv(file, result)
      end
    end
    result
  end
end

if $PROGRAM_NAME == __FILE__
  abort "expected split|package NAME PLATFORM" unless ARGV.length == 3

  case ARGV[0]
  when "split" then ExtensionNative.split(ARGV[1], ARGV[2])
  when "package" then ExtensionNative.package(ARGV[1], ARGV[2], "native")
  else abort "expected split or package"
  end
end
