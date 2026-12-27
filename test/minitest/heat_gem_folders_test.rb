# frozen_string_literal: true

require 'test_helper'
require 'fileutils'
require 'json'
require 'tmpdir'
require_relative '../support/subprocess_helpers'

# Runs a project that has gems installed inside it, such as with Bundler's path set to `.bundle`.
# Only a child process can have its own gem folders.
class Minitest::HeatGemFoldersTest < Minitest::Test
  include SubprocessHelpers

  # Each helper fails for the test that calls it: from an installed gem, a gem from git, and the
  # project's own folder of gems. RubyGems reads its folders from the environment, so their encoding
  # depends on the locale.
  FILES = {
    '.bundle/gems/installed-1.0/lib/installed.rb' => <<~RUBY,
      module Installed
        def self.check(test) = test.assert(false)
        def self.crash = raise('from the gem')
      end
    RUBY
    '.bundle/bundler/gems/fetched-1.0/lib/fetched.rb' => "module Fetched\n  def self.crash = raise('from git')\nend\n",
    'gems/ours/lib/ours.rb' => "module Ours\n  def self.crash = raise('from the project')\nend\n",
    'gem_folders_test.rb' => <<~RUBY
      require 'minitest/autorun'
      Minitest.load :heat if Minitest::VERSION.to_i >= 6
      ENV['GEM_PATH'] = [File.expand_path('.bundle').b, *Gem.path.map(&:b)].join(File::PATH_SEPARATOR)
      Gem.clear_paths
      require_relative '.bundle/gems/installed-1.0/lib/installed'
      require_relative '.bundle/bundler/gems/fetched-1.0/lib/fetched'
      require_relative 'gems/ours/lib/ours'

      class GemFoldersTest < Minitest::Test
        def test_check = Installed.check(self)
        def test_crash = Installed.crash
        def test_fetched = Fetched.crash
        def test_ours = Ours.crash
      end
    RUBY
  }.freeze

  EXPECTED = {
    'test_check' => 'gem_folders_test.rb',
    'test_crash' => 'gem_folders_test.rb',
    'test_fetched' => 'gem_folders_test.rb',
    'test_ours' => 'gems/ours/lib/ours.rb'
  }.freeze

  def test_failures_point_to_the_project_instead_of_its_installed_gems
    stdout, stderr = run_project('--heat-json')

    assert_points_to_the_project(stdout, stderr)
  end

  def test_works_when_the_locale_is_not_utf8
    stdout, stderr = run_project('--heat-json', env: { 'LC_ALL' => 'C', 'LANG' => 'C' })

    assert_points_to_the_project(stdout.force_encoding(Encoding::UTF_8), stderr)
  end

  def test_a_crash_marks_the_projects_line_instead_of_the_gems
    stdout, = run_project('--name', 'test_crash')

    assert_match(/^  lib: installed\.rb:3 in /, stdout)
    assert_match(/^  gem_folders_test\.rb:11 .* ◂$/, stdout)
  end

  def test_works_with_rubygems_off
    script = <<~RUBY
      require 'minitest/heat'
      print defined?(Gem).inspect, ' ', Minitest::Heat::Location.new(pathname: 'lib/minitest/heat.rb', line_number: 1).project_file?
    RUBY
    load_path = $LOAD_PATH.map { |folder| "-I#{folder}" }
    stdout, stderr, = run_child('--disable-gems', *load_path, '-e', script, env: { 'RUBYOPT' => nil })

    assert_equal 'nil true', stdout, stderr
  end

  private

  def assert_points_to_the_project(stdout, stderr)
    result = JSON.parse(stdout)
    locations = result.fetch('issues').to_h { |issue| [issue.fetch('test_name'), issue.dig('failure_location', 'file')] }

    assert_equal EXPECTED, locations.sort.to_h, stderr
    assert_equal EXPECTED.values.uniq.sort, result.fetch('heat_map').map { |hit| hit.fetch('file') }.sort
  end

  # The accent makes the encoding matter
  def run_project(*, env: {})
    Dir.mktmpdir do |directory|
      project = File.join(directory, 'café')
      FILES.each do |name, text|
        FileUtils.mkdir_p(File.dirname(File.join(project, name)))
        File.write(File.join(project, name), text)
      end

      run_child('gem_folders_test.rb', *, env: env, chdir: project)
    end
  end
end
