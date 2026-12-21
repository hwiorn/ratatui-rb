# frozen_string_literal: true

require "bundler/gem_tasks"
require "rspec/core/rake_task"
require "rb_sys/extensiontask"

RSpec::Core::RakeTask.new(:spec)

GEMSPEC = Gem::Specification.load("ratatui-rb.gemspec")

RbSys::ExtensionTask.new("ratatui_rb", GEMSPEC) do |ext|
  ext.lib_dir = "lib/ratatui"
end

task build: :compile
task default: %i[compile spec]
