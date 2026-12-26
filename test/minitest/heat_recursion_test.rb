# frozen_string_literal: true

require 'test_helper'
require_relative '../support/subprocess_helpers'

# Minitest shortens the backtrace of endless recursion, in a format of its own.
class Minitest::HeatRecursionTest < Minitest::Test
  include SubprocessHelpers

  FIXTURE = 'test/files/test_recursion.rb'

  def test_shows_a_method_that_calls_itself_once
    stdout, = run_child(FIXTURE, '--name', 'test_one_method')

    assert_includes stdout, "Broken Test · One method\n#{FIXTURE}:7 ➜ 15\n"
    assert_match(/^  #{FIXTURE}:15 in \S+ ➜ `def down.*` \(repeats [\d,]+ times\) · Most Recently Modified File ◂$/, stdout)
    assert_equal 1, stdout.scan("#{FIXTURE}:15 in").size
    refute_includes stdout, 'Unrecognized'
  end

  def test_shows_the_size_of_a_loop_between_methods
    stdout, = run_child(FIXTURE, '--name', 'test_two_methods')

    assert_equal 1, stdout.scan(/\(part of a 2-line loop that repeats [\d,]+ times\)$/).size
    refute_includes stdout, 'Unrecognized'
  end

  def test_labels_a_crash_in_rubys_own_method_the_same_on_every_ruby
    stdout, = run_child(FIXTURE, '--name', 'test_ruby_method')

    assert_includes stdout, "Broken Test · Ruby method\n#{FIXTURE}:11 ➜ 11\n"
    refute_includes stdout, 'Unrecognized'
  end
end
