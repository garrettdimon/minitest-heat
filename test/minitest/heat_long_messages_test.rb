# frozen_string_literal: true

require 'test_helper'
require 'json'
require_relative '../support/subprocess_helpers'

class Minitest::HeatLongMessagesTest < Minitest::Test
  include SubprocessHelpers

  NOTE = '(shortened, run with --verbose for the rest)'

  def test_short_messages_have_no_note
    refute_includes run_fixture('short_error'), NOTE
    refute_includes run_fixture('error_ending_with_a_newline'), NOTE
  end

  def test_messages_with_more_lines_have_a_note
    stdout = run_fixture('two_errors')

    assert_includes stdout, "RuntimeError: Validation failed:\n#{NOTE}\n"
    assert_includes stdout, "RuntimeError: Cleanup failed:\n#{NOTE}\n"
    refute_includes stdout, "\n- Name is missing"
  end

  def test_long_lines_have_a_note
    stdout = run_fixture('long_line')

    assert_includes stdout, "...\n#{NOTE}\n"
    refute_includes stdout, 'long the end'
  end

  def test_verbose_shows_whole_messages_once
    stdout = run_fixture('two_errors', '--verbose')

    assert_includes stdout, "RuntimeError: Validation failed:\n- Name is missing\n- Email is missing\n  #{ROOT}/test/files"
    assert_includes stdout, "RuntimeError: Cleanup failed:\n- upload.png\n"
    assert_equal 1, stdout.scan("\n- Email is missing").size
    refute_includes stdout, NOTE
  end

  def test_verbose_keeps_a_last_line_of_dashes
    assert_includes run_fixture('dashes', '--verbose'), "Validation failed:\n---------------\n"
  end

  def test_verbose_shows_whole_long_lines
    assert_includes run_fixture('long_line', '--verbose'), 'long the end'
  end

  def test_json_messages_keep_the_backtrace
    issue = JSON.parse(run_fixture('short_error', '--heat-json')).fetch('issues').first

    assert_match(/\ARuntimeError: Only one line\n    \S+:12:in/, issue.fetch('message'))
  end

  private

  def run_fixture(scenario, *)
    stdout, stderr, = run_child('test/files/test_long_messages.rb', '--name', "test_#{scenario}", *)
    refute_empty stdout, stderr
    stdout
  end
end
