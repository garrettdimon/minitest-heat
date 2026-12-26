# frozen_string_literal: true

require 'test_helper'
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

  def test_text_output_displays_every_issue
    stdout, stderr, status = run_suite

    assert_equal 1, status.exitstatus, stderr
    refute_includes stdout + stderr, 'Sorry'
    assert_includes stdout, 'file contained café'
    assert_includes stdout, "ArgumentError: naïve failure\n▸ thing.rb:2 in "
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
      files.each { |name, text| File.write(File.join(project, name), text) }

      stdout, stderr, status = Open3.capture3(
        { 'LC_ALL' => 'C', 'LANG' => 'C', 'MT_NO_PLUGINS' => nil },
        RbConfig.ruby, "-I#{LIB}", *,
        chdir: project, binmode: true
      )
      [stdout.force_encoding(Encoding::UTF_8), stderr.force_encoding(Encoding::UTF_8), status]
    end
  end
end
