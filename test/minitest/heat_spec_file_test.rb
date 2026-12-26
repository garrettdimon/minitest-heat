# frozen_string_literal: true

require 'test_helper'
require 'json'
require_relative '../support/subprocess_helpers'

# Files written with Minitest::Spec are usually named `*_spec.rb`, not `*_test.rb`.
class Minitest::HeatSpecFileTest < Minitest::Test
  include SubprocessHelpers

  FIXTURE = 'test/files/order_spec.rb'
  LINES = File.readlines(File.expand_path("../../#{FIXTURE}", __dir__), chomp: true)

  def test_text_shows_the_failing_line
    stdout, stderr, = run_child(FIXTURE, '--name', '/fails/')
    heading = "#{FIXTURE}:#{line_of("it 'fails'")} ➜ #{line_of('_(total)')}\n  _(total).must_equal 2\n"

    assert_includes stdout, heading, stderr
  end

  def test_only_crashes_in_the_spec_are_broken_tests
    stdout, stderr, = run_child(FIXTURE, '--heat-json')
    issues = JSON.parse(stdout).fetch('issues').map do |issue|
      [issue.fetch('type'), *issue.fetch('failure_location').values_at('file', 'line')]
    end

    assert_equal(
      [
        ['broken', FIXTURE, line_of('total.fetch')],
        ['broken', FIXTURE, line_of('raise')],
        ['error', 'test/files/exit_status_source.rb', 5],
        ['failure', FIXTURE, line_of('_(total)')]
      ],
      issues.sort, stderr
    )
  end

  private

  def line_of(text) = LINES.index { |line| line.strip.start_with?(text) } + 1
end
