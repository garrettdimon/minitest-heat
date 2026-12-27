# frozen_string_literal: true

require 'test_helper'
require 'json'
require_relative '../support/subprocess_helpers'

class Minitest::HeatRailsTest < Minitest::Test
  include SubprocessHelpers

  FIXTURE = 'test/files/test_rails_reporter.rb'

  def test_prints_each_failure_once
    stdout, = run_fixture('failure')

    assert_equal 1, stdout.scan("Expected: 1\n").size, stdout
    refute_includes stdout, 'Rails printed'
  end

  def test_shows_the_rerun_command_while_running_rails_tests
    line = File.readlines(FIXTURE).index { |text| text.include?('def test_2_failure') } + 1

    assert_includes run_fixture('failure', env: { 'RAILS_ENV' => 'test' }).first, "\nbin/rails test #{FIXTURE}:#{line}\n"
    assert_includes run_fixture('failure', env: { 'RAILS_MINITEST_PLUGIN' => '1' }).first, "\nbin/rails test #{FIXTURE}:#{line}\n"
    assert_includes run_fixture('skip', env: { 'RAILS_ENV' => 'test' }).first, "\nbin/rails test #{FIXTURE}:"
    refute_includes run_fixture('failure').first, 'bin/rails test'
  end

  def test_fail_fast_stops_after_reporting_the_failure
    { 'failure' => 'Expected: 1', 'skip_then_error' => 'teardown broke' }.each do |scenario, message|
      stdout, _, status = run_fixture(scenario, '--fail-fast')

      assert_equal 1, status.exitstatus
      assert_includes stdout, message
      assert_includes stdout, ' 2 tests '
    end
  end

  def test_fail_fast_stops_when_a_failure_cannot_be_recorded
    stdout, stderr, status = run_fixture('unprintable', '--fail-fast')

    assert_equal 1, status.exitstatus
    assert_includes stderr, 'encountered an exception recording an issue'
    assert_includes stdout, ' 1 test '
  end

  def test_fail_fast_ignores_skips
    %w[skip skip_then_assertion].each do |scenario|
      stdout, _, status = run_fixture(scenario, '--fail-fast')

      assert_equal 0, status.exitstatus
      assert_includes stdout, ' 3 tests '
    end
  end

  def test_fail_fast_reports_when_tests_run_in_threads
    stdout, _, status = run_fixture('failure', '--fail-fast', env: { 'HEAT_TEST_THREADS' => '1', 'MT_CPU' => '2' })

    assert_equal 1, status.exitstatus
    assert_equal 1, stdout.scan("Expected: 1\n").size, stdout
    refute_includes stdout, 'Rails printed'
  end

  def test_fail_fast_reports_when_several_threads_fail_together
    threads = { 'HEAT_TEST_THREADS' => '1', 'MT_CPU' => '10' }
    stdout, stderr, status = run_fixture('together_\d', '--fail-fast', '--heat-json', env: threads)

    assert_equal 1, status.exitstatus
    refute_includes stderr, 'Interrupt'
    assert_operator JSON.parse(stdout).fetch('statistics').fetch('failures'), :>=, 1
  end

  def test_reports_what_ran_when_a_test_ends_the_run
    %w[exit terminated].each do |scenario|
      stdout, _, status = run_fixture(scenario, '--heat-json')
      result = JSON.parse(stdout)

      assert_equal 1, status.exitstatus
      assert_equal 'failed', result.fetch('status')
      assert_equal 1, result.fetch('statistics').fetch('total')
    end
  end

  def test_fails_when_several_threads_end_the_run
    threads = { 'HEAT_TEST_THREADS' => '1', 'MT_CPU' => '10' }
    stdout, _, status = run_fixture('exits_\d', '--heat-json', env: threads)

    assert_equal 1, status.exitstatus
    assert_equal 'failed', JSON.parse(stdout).fetch('status')
  end

  def test_only_the_process_that_started_the_run_reports
    stdout, = run_fixture('fork', '--heat-json')

    assert_equal 3, JSON.parse(stdout).fetch('statistics').fetch('total')
  end

  def test_only_test_ending_the_run_is_not_called_an_empty_filter
    _, stderr, status = run_child(FIXTURE, '--name', 'test_2_exit')

    assert_equal 1, status.exitstatus
    refute_includes stderr, 'Nothing ran'
  end

  def test_reports_when_threads_running_tests_crash
    threads = { 'HEAT_TEST_THREADS' => '1', 'HEAT_TEST_CRASHES' => '1', 'MT_CPU' => '10' }
    stdout, _, status = run_fixture('together_\d', '--heat-json', env: threads)

    assert_equal 1, status.exitstatus
    assert_operator JSON.parse(stdout).fetch('statistics').fetch('failures'), :>=, 1
  end

  def test_tests_run_again_in_the_same_process_after_threads_stop
    stdout, stderr, = run_child('test/files/test_two_runs.rb')

    assert_includes stderr, 'passed: [false, false]'
    assert_equal 2, stdout.scan(/^\d+ Failures?/).length
  end

  def test_json_is_the_only_output_with_every_option
    stdout, _, status = run_fixture('failure', '--heat-json', '--verbose', '--fail-fast', '--seed=12345')
    result = JSON.parse(stdout)

    assert_equal 1, status.exitstatus
    assert_equal 12_345, result.fetch('seed')
    assert_equal 2, result.fetch('statistics').fetch('total')
  end

  def test_verbose_shows_each_test_with_its_time_and_marker
    stdout, = run_fixture('failure', '--verbose')

    assert_match(/^RailsReporterTest#test_1_passes = 0\.\d\d s = ·\nRailsReporterTest#test_2_failure = 0\.\d\d s = F\n/, stdout)
  end

  def test_verbose_shows_why_a_test_was_skipped
    assert_includes run_fixture('skip', '--verbose').first, "\nnot ready\n"
    refute_includes run_fixture('skip').first, "\nnot ready\n"
  end

  def test_backtrace_shows_every_line_without_whole_messages
    stdout, = run_fixture('long_error', '--backtrace')

    assert_includes stdout, "\n  #{Minitest::Heat.minitest_test_path}:"
    refute_includes stdout, "\nsecond line"
    refute_includes run_fixture('long_error').first, Minitest::Heat.minitest_test_path
  end

  private

  def run_fixture(scenario, *, env: {})
    run_child(FIXTURE, '--name', "/_1_passes|_2_#{scenario}$|_3_last/", *, env: env)
  end
end
