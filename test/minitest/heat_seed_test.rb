# frozen_string_literal: true

require 'test_helper'
require 'json'
require_relative '../support/subprocess_helpers'

class Minitest::HeatSeedTest < Minitest::Test
  include SubprocessHelpers

  FIXTURE = 'test/files/test_exit_status.rb'

  def test_given_seed_is_in_the_json
    stdout, = run_child(FIXTURE, '--name=test_passing', '--heat-json', '--seed=12345')

    assert_equal 12_345, JSON.parse(stdout).fetch('seed')
  end

  def test_generated_seed_comes_before_the_first_test
    stdout, = run_child(FIXTURE, '--name=test_passing')

    assert_match(/\A\s*--seed=\d+\n\n·/, stdout)
  end

  def test_printed_seed_repeats_the_run_through_rake
    stdout, = run_child(FIXTURE, '--name=test_passing')
    seed = stdout[/--seed\S+/]
    refute_nil seed, stdout

    stdout, stderr, status = run_child(
      '-S', 'rake', 'test', "TEST=#{FIXTURE}", "TESTOPTS=#{seed} --name=test_passing"
    )

    assert status.success?, stderr
    assert_includes stdout, "\n#{seed}\n"
  end
end
