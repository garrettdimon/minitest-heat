# frozen_string_literal: true

require 'test_helper'
require 'json'
require_relative '../support/subprocess_helpers'

# The fixture's tests are all wrapped by a helper that isn't where any of them went wrong.
class Minitest::HeatCrashLocationsTest < Minitest::Test
  include SubprocessHelpers

  FIXTURE = 'test/files/test_crash_locations.rb'

  def test_heat_map_names_each_test_that_shares_a_setup
    stdout, = run_child(FIXTURE, '--name', '/shared/')

    assert_includes stdout, <<~TEXT
      #{FIXTURE} · 11✕2#{' '}
        Line 11 issues triggered from:
        ➜ #{FIXTURE}:16 in test_shared_first ➜ `def test_shared_first; end`
        ➜ #{FIXTURE}:18 in test_shared_second ➜ `def test_shared_second; end`
    TEXT
    refute_includes stdout, 'around_tests.rb'
  end

  def test_json_names_the_line_that_raised_or_failed
    stdout, = run_child(FIXTURE, '--name', '/direct|yielded|assertion|super/', '--heat-json')
    lines = JSON.parse(stdout).fetch('issues').to_h do |issue|
      [issue.fetch('test_name'), issue.fetch('failure_location').values_at('file', 'line')]
    end

    expected = { 'test_direct' => 23, 'test_yielded' => 27, 'test_assertion' => 31, 'test_wrong_super' => 13 }
    assert_equal(expected.transform_values { |line| [FIXTURE, line] }, lines)
  end
end
