# frozen_string_literal: true

require 'test_helper'
require 'json'
require 'tmpdir'
require_relative '../support/subprocess_helpers'

# A test can change folders and never change back, or delete the folder it's in.
class Minitest::HeatLeavesFolderTest < Minitest::Test
  include SubprocessHelpers

  FIXTURE = 'test/files/test_leaves_folder.rb'
  LINES = File.readlines(File.expand_path("../../#{FIXTURE}", __dir__), chomp: true)

  def test_json_names_the_failing_lines_after_a_test_leaves
    %w[changes deletes].each do |leaving|
      stdout, stderr, status = run_child(FIXTURE, '--name', "/#{leaving}|crash|failure/", '--heat-json')
      issues = JSON.parse(stdout).fetch('issues')

      assert_equal 1, status.exitstatus, stderr
      assert_equal(
        { 'broken' => [FIXTURE, line_of('raise')], 'failure' => [FIXTURE, line_of('flunk')] },
        issues.to_h { |issue| [issue.fetch('type'), issue.fetch('failure_location').values_at('file', 'line')] }
      )
    end
  end

  def test_text_shows_the_failing_lines_after_a_test_leaves
    %w[changes deletes].each do |leaving|
      stdout, stderr, = run_child(FIXTURE, '--name', "/#{leaving}|crash|failure/")

      assert_includes stdout, "\n  flunk 'failed after leaving'\n", stderr
      assert_includes stdout, "\n  #{FIXTURE}:#{line_of('raise')} in "
      assert_includes stdout, "\n#{FIXTURE} · "
      refute_includes stdout + stderr, 'Sorry'
    end
  end

  def test_names_the_failing_lines_when_threads_leave
    stdout, = run_child(FIXTURE, '--name', '/changes|crash|failure/', '--heat-json', env: { 'HEAT_TEST_THREADS' => '1' })
    files = JSON.parse(stdout).fetch('issues').map { |issue| issue.fetch('failure_location').fetch('file') }

    assert_equal [FIXTURE, FIXTURE], files, stdout
  end

  def test_passes_when_a_slow_test_runs_after_the_folder_is_deleted
    stdout, stderr, status = run_child(FIXTURE, '--name', '/deletes|slow/', '--heat-json')

    assert_equal 0, status.exitstatus, stderr
    assert_equal [FIXTURE], JSON.parse(stdout).fetch('heat_map').map { |file| file.fetch('file') }, stdout
  end

  def test_reports_when_the_folder_is_deleted_while_tests_load
    { 'test_2_slow' => 0, 'test_2_failure' => 1 }.each do |test, exit_status|
      environment = { 'HEAT_TEST_LEAVE_WHILE_LOADING' => '1', 'PWD' => ROOT }
      stdout, stderr, status = run_child(FIXTURE, '--name', test, '--heat-json', env: environment)

      assert_equal exit_status, status.exitstatus, stderr
      assert_equal [FIXTURE], JSON.parse(stdout).fetch('heat_map').map { |file| file.fetch('file') }, stdout
    end
  end

  def test_passes_when_nothing_says_where_the_run_started
    environment = { 'HEAT_TEST_LEAVE_WHILE_LOADING' => '1', 'PWD' => nil }
    _, stderr, status = run_child(FIXTURE, '--name', 'test_2_slow', env: environment)

    assert_equal 0, status.exitstatus, stderr
  end

  private

  def line_of(text) = LINES.index { |line| line.strip.start_with?(text) } + 1
end
