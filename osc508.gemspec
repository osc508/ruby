# frozen_string_literal: true

require_relative "lib/osc508/version"

Gem::Specification.new do |spec|
  spec.name = "osc508"
  spec.version = OSC508::VERSION
  spec.authors = ["Henry Catalini Smith"]
  spec.email = ["henry@catalinismith.se"]
  spec.summary = "OSC 508 for Ruby. Make terminal programs accessible."
  spec.description = "Adds OSC 508 support to terminal programs, which gives screen readers and other " \
                     "assistive technology an accessibility tree instead of a grid of characters. It has " \
                     "no dependencies, and isn't tied to a TUI framework."
  spec.homepage = "https://osc508.github.io"
  spec.license = "MIT"
  spec.required_ruby_version = ">= 3.2"
  spec.metadata = {
    "source_code_uri" => "https://github.com/osc508/ruby",
    "bug_tracker_uri" => "https://github.com/osc508/ruby/issues",
    "changelog_uri" => "https://github.com/osc508/ruby/blob/main/CHANGELOG.md",
    "allowed_push_host" => "https://rubygems.org",
    "rubygems_mfa_required" => "true"
  }
  spec.files = Dir["lib/**/*.rb", "sig/**/*.rbs", "examples/**/*.rb", "README.md", "CHANGELOG.md", "LICENSE",
                   base: __dir__]
end
