# frozen_string_literal: true

require 'test_helper'
require 'stringio'

class Minitest::Heat::OutputTest < Minitest::Test
  def setup
    @stream = StringIO.new
    @output = ::Minitest::Heat::Output.new(@stream)

    @source_filename = "#{Dir.pwd}/test/files/source.rb"
    @test_filename = "#{Dir.pwd}/test/minitest/heat/output_test.rb"
    @location = [@test_filename, 1]
    @source_backtrace = [
      "#{@source_filename}:1:in `method_name'",
      "#{@test_filename}:1:in `other_method_name'"
    ]
  end

  def test_initialization_with_default_stream
    output = ::Minitest::Heat::Output.new

    assert_respond_to output, :print
    assert_respond_to output, :puts
  end

  def test_initialization_with_custom_stream
    stream = StringIO.new
    output = ::Minitest::Heat::Output.new(stream)

    assert_equal stream, output.stream
  end

  def test_print_outputs_to_stream
    @output.print('test')

    assert_equal 'test', @stream.string
  end

  def test_puts_outputs_to_stream_with_newline
    @output.puts('test')

    assert_equal "test\n", @stream.string
  end

  def test_newline_is_alias_for_puts
    @output.newline

    assert_equal "\n", @stream.string
  end

  def test_marker_for_each_issue_type
    issue_types = %i[error broken failure skipped painful slow success]

    issue_types.each do |issue_type|
      stream = StringIO.new
      output = ::Minitest::Heat::Output.new(stream)
      output.marker(issue_type)

      refute_empty stream.string, "Expected marker for #{issue_type}"
    end
  end

  def test_compact_summary_outputs_results
    results = ::Minitest::Heat::Results.new
    timer = ::Minitest::Heat::Timer.new
    timer.start!
    timer.stop!

    @output.compact_summary(results, timer)

    refute_empty @stream.string
  end

  def test_heat_map_outputs_map
    results = ::Minitest::Heat::Results.new
    results.record(build_issue(passed: false))

    @output.heat_map(results)

    assert_includes @stream.string, results.issues.first.locations.most_relevant.filename
    refute_includes @stream.string, 'Sorry'
  end

  def test_issue_details_handles_failure
    issue = build_issue(passed: false)

    @output.issue_details(issue)

    refute_empty @stream.string
  end

  def test_issue_details_handles_error
    issue = build_issue(error: true, backtrace: @source_backtrace)

    @output.issue_details(issue)

    refute_empty @stream.string
  end

  def test_issue_details_handles_skipped
    issue = build_issue(skipped: true)

    @output.issue_details(issue)

    refute_empty @stream.string
  end

  def test_issue_details_handles_slow
    slow_threshold = Minitest::Heat.configuration.slow_threshold
    issue = build_issue(passed: true, execution_time: slow_threshold)

    @output.issue_details(issue)

    refute_empty @stream.string
  end

  def test_issues_list_outputs_issues
    results = ::Minitest::Heat::Results.new
    results.record(build_issue(passed: false))

    @output.issues_list(results)

    refute_empty @stream.string
  end

  def test_issues_list_respects_issue_priority
    slow = build_issue(passed: true, execution_time: Minitest::Heat.configuration.slow_threshold)
    skip = build_issue(skipped: true)
    failure = build_issue
    broken = build_issue(error: true, backtrace: @source_backtrace.last(1))
    error = build_issue(error: true, backtrace: @source_backtrace)

    # Issues print from least to most critical, so the most critical is closest to the prompt
    assert_equal ['Failure', 'Broken Test', 'Error'], headings_for(slow, skip, error, broken, failure)
    assert_equal ['Skipped'], headings_for(slow, skip)
    assert_equal ['Passed but Slow'], headings_for(slow)
  end

  def test_compact_summary_handles_exception_gracefully
    results = Object.new # Invalid results object to trigger error

    # Should not raise, but output guidance
    @output.compact_summary(results, nil)

    assert_includes @stream.string, 'Minitest Heat'
  end

  private

  # The heading of each issue in the order they print
  def headings_for(*issues)
    results = ::Minitest::Heat::Results.new
    issues.each { |issue| results.record(issue) }
    stream = StringIO.new
    ::Minitest::Heat::Output.new(stream).issues_list(results)

    stream.string.scan(/^(.+?) · Method/).flatten
  end
end
