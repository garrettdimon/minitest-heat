# frozen_string_literal: true

require_relative 'lib/minitest/heat/version'

Gem::Specification.new do |spec|
  spec.name          = 'minitest-heat'
  spec.version       = Minitest::Heat::VERSION
  spec.authors       = ['Garrett Dimon']
  spec.email         = ['email@garrettdimon.com']

  spec.summary       = 'Presents test results in a visual manner to guide you to where to look first.'
  spec.description   = 'Presents test results in a visual manner to guide you to where to look first.'
  spec.homepage      = 'https://github.com/garrettdimon/minitest-heat'
  spec.license       = 'MIT'
  spec.required_ruby_version = Gem::Requirement.new('>= 3.2')

  spec.metadata['homepage_uri'] = spec.homepage
  spec.metadata['bug_tracker_uri'] = 'https://github.com/garrettdimon/minitest-heat/issues'
  spec.metadata['changelog_uri'] = 'https://github.com/garrettdimon/minitest-heat/blob/main/CHANGELOG.md'
  spec.metadata['documentation_uri'] = 'https://www.rubydoc.info/gems/minitest-heat'
  spec.metadata['source_code_uri'] = 'https://github.com/garrettdimon/minitest-heat'
  spec.metadata['wiki_uri'] = 'https://github.com/garrettdimon/minitest-heat/wiki'
  spec.metadata['rubygems_mfa_required'] = 'true'

  # Package only what someone using the gem needs. Listing what goes in, instead of what stays
  # out, keeps new development files from ending up in a release.
  packaged_root_files = %w[README.md CHANGELOG.md LICENSE.txt CODE_OF_CONDUCT.md minitest-heat.gemspec]
  spec.files = Dir.chdir(File.expand_path(__dir__)) do
    `git ls-files -z`.split("\x0").select { |f| f.start_with?('lib/') || packaged_root_files.include?(f) }
  end
  spec.require_paths = ['lib']

  spec.add_dependency 'minitest', '>= 5.22.3', '< 7'
end
