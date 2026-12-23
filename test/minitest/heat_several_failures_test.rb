# frozen_string_literal: true

require 'test_helper'
require 'json'
require_relative '../support/subprocess_helpers'

# A test can fail more than once, such as when an assertion fails and then `teardown` raises.
class Minitest::HeatSeveralFailuresTest < Minitest::Test
  include SubprocessHelpers

  def test_error_leads_and_assertion_is_attached
    results, status = run_json('assertion_then_error')
    issue = results.fetch('issues').first
    attached = issue.fetch('additional_failures').first

    assert_equal 1, status.exitstatus
    assert_equal 1, results.fetch('statistics').fetch('total')
    assert_equal 'broken', issue.fetch('type')
    assert_includes issue.fetch('message'), 'teardown broke'
    assert_equal 'failure', attached.fetch('type')
    assert_equal "Expected: 1\n  Actual: 2", attached.fetch('message')
    assert_equal 22, attached.fetch('failure_location').fetch('line')
  end

  def test_first_of_two_errors_leads
    results, = run_json('error_then_error')
    issue = results.fetch('issues').first

    assert_includes issue.fetch('message'), 'test broke'
    assert_includes issue.fetch('additional_failures').first.fetch('message'), 'teardown broke'
  end

  def test_every_failure_counts_in_the_heat_map
    results, = run_json('assertion_then_error')
    lines = results.fetch('heat_map').first.fetch('lines')

    assert_equal([[15, ['broken']], [22, ['failure']]], lines.map { |line| line.values_at('line', 'types') })
  end

  def test_error_after_a_skip_leads_and_fails_the_run
    results, status = run_json('skip_then_error')
    issue = results.fetch('issues').first

    assert_equal 1, status.exitstatus
    assert_equal 'failed', results.fetch('status')
    assert_includes issue.fetch('message'), 'teardown broke'
    assert_equal(['skipped'], issue.fetch('additional_failures').map { |failure| failure.fetch('type') })
    assert_equal([['broken']], results.fetch('heat_map').first.fetch('lines').map { |line| line.fetch('types') })
  end

  # Minitest counts this as a skip and passes, so Heat does too.
  def test_failed_assertion_after_a_skip_stays_a_passing_skip
    results, status = run_json('skip_then_assertion')
    issue = results.fetch('issues').first

    assert_equal 0, status.exitstatus
    assert_equal 1, results.fetch('statistics').fetch('skipped')
    assert_equal 'not ready', issue.fetch('message')
    assert_empty issue['additional_failures'].to_a
  end

  def test_unreadable_error_does_not_hide_a_readable_failure
    results, status = run_json('assertion_then_unprintable')
    issue = results.fetch('issues').first

    assert_equal 1, status.exitstatus
    assert_equal 'failure', issue.fetch('type')
    assert_includes issue.fetch('message'), 'Expected: 1'
    assert_includes issue.fetch('additional_failures').first.fetch('message'), "UnprintableError: message couldn't be read"
  end

  def test_unreadable_error_after_a_skip_fails_the_run
    results, status = run_json('skip_then_unprintable')

    assert_equal 1, status.exitstatus
    assert_equal 1, results.fetch('statistics').fetch('broken')
  end

  def test_text_output_shows_every_failure
    stdout, = run_fixture('assertion_then_error')

    assert_includes stdout, 'RuntimeError: teardown broke'
    assert_includes stdout, <<~TEXT
      Also Failure · test/files/test_several_failures.rb:22
        assert_equal 1, 2
      Expected: 1
        Actual: 2
    TEXT
  end

  private

  def run_json(scenario)
    stdout, stderr, status = run_fixture(scenario, '--heat-json')
    refute_empty stdout, "Child exited #{status.exitstatus}: #{stderr}"

    [JSON.parse(stdout), status]
  end

  def run_fixture(scenario, *)
    run_child('test/files/test_several_failures.rb', '--name', "test_#{scenario}", *)
  end
end
