# frozen_string_literal: true

require 'test_helper'
require 'fileutils'
require 'json'
require 'open3'
require 'rbconfig'
require 'tmpdir'

# Runs a small suite in a child process under `LC_ALL=C` from a project directory whose name
# contains non-ASCII characters. Ruby then labels the working directory, backtrace paths and
# text read from files with non-UTF-8 encodings, which a single process can't simulate.
class Minitest::HeatNonUtf8LocaleTest < Minitest::Test
  LIB = File.expand_path('../../lib', __dir__)

  SOURCE = <<~RUBY
    class Thing
      def call = raise(ArgumentError, 'naïve failure')
    end
  RUBY

  TEST = <<~RUBY
    require 'minitest/autorun'
    Minitest.load :heat if Minitest::VERSION.to_i >= 6
    require_relative 'thing'

    class EncodingScenarioTest < Minitest::Test
      def test_error_from_source = Thing.new.call

      def test_failure_with_message_read_from_a_file
        flunk "file contained \#{File.read(File.join(__dir__, 'data.txt')).chomp}"
      end

      def test_plain_failure = assert_equal(1, 2)

      def test_failure_then_teardown_error = flunk('assertion naïve')

      def teardown
        raise 'teardown naïve' if name == 'test_failure_then_teardown_error'
      end
    end
  RUBY

  # Each helper fails for the test that calls it: from an installed gem, a gem from git, and the project.
  # RubyGems reads its folders from the environment, where this locale makes them binary.
  GEMS_TEST = <<~RUBY
    require 'minitest/autorun'
    Minitest.load :heat if Minitest::VERSION.to_i >= 6
    Gem.paths = { 'GEM_PATH' => [File.expand_path('.bundle'), *Gem.path].join(File::PATH_SEPARATOR).b }
    require_relative '.bundle/gems/installed-1.0/lib/installed'
    require_relative '.bundle/bundler/gems/fetched-1.0/lib/fetched'
    require_relative 'gems/ours/lib/ours'

    class GemFoldersTest < Minitest::Test
      def test_installed = Installed.check(self)
      def test_fetched = Fetched.call
      def test_ours = Ours.call
    end
  RUBY

  # Run by its relative path, which Ruby then uses for the test's location. Minitest 6 can't handle
  # a program name with non-ASCII characters in this locale, so the program gets another name.
  RELATIVE_TEST = <<~RUBY
    $0 = 'tests'
    require 'minitest/autorun'
    Minitest.load :heat if Minitest::VERSION.to_i >= 6
    require 'minitest/heat'
    Minitest::Heat.configure { |config| config.slow_threshold = 0.01 }

    class RelativePathTest < Minitest::Test
      def test_failure = flunk
      def test_slow = sleep(0.02)
    end
  RUBY

  def test_reports_a_file_with_a_relative_non_ascii_path
    { 'test_failure' => 1, 'test_slow' => 0 }.each do |test, exit_status|
      stdout, stderr, status = run_project({ 'commandé_test.rb' => RELATIVE_TEST }, 'commandé_test.rb', '--name', test, '--heat-json')
      locations = JSON.parse(stdout).fetch('issues').map { |issue| issue.fetch('test_location').fetch('file') }

      assert_equal exit_status, status.exitstatus, stderr
      assert_equal ['commandé_test.rb'], locations, stdout
    end
  end

  def test_json_output_reports_every_issue
    stdout, stderr, status = run_suite('--heat-json')
    issues = JSON.parse(stdout).fetch('issues')

    assert_equal 1, status.exitstatus, stderr
    refute_includes stderr, 'Sorry'
    assert_equal %w[broken error failure failure], issues.map { |issue| issue.fetch('type') }.sort
    assert(issues.any? { |issue| issue.fetch('message').include?('file contained café') }, stdout)
    assert(issues.any? { |issue| issue.fetch('message').start_with?('ArgumentError: naïve failure') }, stdout)
  end

  def test_json_output_reports_every_failure_of_one_test
    stdout, = run_suite('--heat-json')
    issue = JSON.parse(stdout).fetch('issues').find { |entry| entry.fetch('type') == 'broken' }

    assert_includes issue.fetch('message'), 'RuntimeError: teardown naïve'
    assert_equal(['assertion naïve'], issue.fetch('additional_failures').map { |failure| failure.fetch('message') })
  end

  def test_json_output_reports_locations_relative_to_the_project
    stdout, = run_suite('--heat-json')
    files = JSON.parse(stdout).fetch('issues').map { |issue| issue.fetch('failure_location').fetch('file') }

    assert_equal [*['encoding_scenario_test.rb'] * 3, 'thing.rb'], files.sort, stdout
  end

  def test_only_gems_installed_in_the_project_are_left_out_of_locations
    files = {
      '.bundle/gems/installed-1.0/lib/installed.rb' => "module Installed\n  def self.check(test) = test.assert(false)\nend\n",
      '.bundle/bundler/gems/fetched-1.0/lib/fetched.rb' => "module Fetched\n  def self.call = raise('fetched')\nend\n",
      'gems/ours/lib/ours.rb' => "module Ours\n  def self.call = raise('ours')\nend\n",
      'gem_folders_test.rb' => GEMS_TEST
    }
    stdout, stderr, = run_project(files, 'gem_folders_test.rb', '--heat-json')
    result = JSON.parse(stdout)
    locations = result.fetch('issues').to_h { |issue| [issue.fetch('test_name'), issue.fetch('failure_location').fetch('file')] }

    expected = { 'test_installed' => 'gem_folders_test.rb', 'test_fetched' => 'gem_folders_test.rb', 'test_ours' => 'gems/ours/lib/ours.rb' }
    assert_equal expected, locations, stderr
    assert_equal expected.values.uniq.sort, result.fetch('heat_map').map { |hit| hit.fetch('file') }.sort
  end

  def test_text_output_displays_every_issue
    stdout, stderr, status = run_suite

    assert_equal 1, status.exitstatus, stderr
    refute_includes stdout + stderr, 'Sorry'
    assert_includes stdout, 'file contained café'
    assert_includes stdout, "ArgumentError: naïve failure\n  thing.rb:2 in "
    assert_includes stdout, 'Expected: 1'
    assert_includes stdout, 'RuntimeError: teardown naïve'
    assert_includes stdout, 'assertion naïve'
  end

  private

  def run_suite(*)
    run_project({ 'thing.rb' => SOURCE, 'data.txt' => "café\n", 'encoding_scenario_test.rb' => TEST }, 'encoding_scenario_test.rb', *)
  end

  def run_project(files, *)
    Dir.mktmpdir do |tmp|
      project = File.join(tmp, 'café')
      Dir.mkdir(project)
      files.each do |name, text|
        FileUtils.mkdir_p(File.dirname(File.join(project, name)))
        File.write(File.join(project, name), text)
      end

      stdout, stderr, status = Open3.capture3(
        { 'LC_ALL' => 'C', 'LANG' => 'C', 'MT_NO_PLUGINS' => nil },
        RbConfig.ruby, "-I#{LIB}", *,
        chdir: project, binmode: true
      )
      [stdout.force_encoding(Encoding::UTF_8), stderr.force_encoding(Encoding::UTF_8), status]
    end
  end
end
