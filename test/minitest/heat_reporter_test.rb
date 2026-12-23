# frozen_string_literal: true

require 'test_helper'
require 'minitest/heat_reporter'
require 'stringio'
require 'json'

class Minitest::HeatReporterTest < Minitest::Test
  def setup
    @io = StringIO.new
    @options = {}
    @reporter = Minitest::HeatReporter.new(@io, @options)
  end

  def test_passed_is_public_method
    # Minitest calls passed? on reporters to determine overall result
    assert_respond_to @reporter, :passed?
    refute @reporter.passed?.nil?
  end

  def test_passed_returns_true_when_no_failures_or_errors
    @reporter.start

    assert @reporter.passed?
  end

  def test_passed_returns_false_when_failures_exist
    @reporter.start
    @reporter.results.record(build_issue(passed: false))

    refute @reporter.passed?
  end

  def test_json_output_is_false_by_default
    refute @reporter.json_output?
  end

  def test_json_output_is_true_when_option_set
    reporter = Minitest::HeatReporter.new(@io, heat_json: true)

    assert reporter.json_output?
  end

  def test_report_outputs_json_when_json_output_enabled
    reporter = Minitest::HeatReporter.new(@io, heat_json: true)
    reporter.start
    reporter.timer.stop!

    reporter.report

    output = @io.string
    parsed = JSON.parse(output)

    assert_equal '1.0', parsed['version']
    assert parsed.key?('statistics')
    assert parsed.key?('timing')
    assert parsed.key?('heat_map')
    assert parsed.key?('issues')
  end

  def test_report_outputs_text_by_default
    @reporter.start
    @reporter.timer.stop!

    @reporter.report

    output = @io.string
    # Text output doesn't start with JSON brace
    refute output.strip.start_with?('{')
  end

  def test_starts_with_the_seed
    Minitest::HeatReporter.new(@io, seed: 12_345).start

    assert_equal "\n--seed=12345\n\n", @io.string
  end

  def test_starts_without_a_seed_line_when_there_is_no_seed
    @reporter.start

    assert_equal "\n\n", @io.string
  end

  def test_json_has_the_seed
    Minitest::HeatReporter.new(@io, heat_json: true, seed: 12_345).tap(&:start).report

    assert_equal 12_345, JSON.parse(@io.string).fetch('seed')
  end

  def test_json_seed_is_null_when_there_is_no_seed
    Minitest::HeatReporter.new(@io, heat_json: true).tap(&:start).report

    assert_nil JSON.parse(@io.string).fetch('seed')
  end

  # Rails records these after the run ends, so raising would lose the report
  def test_fail_fast_does_not_stop_for_a_test_from_a_crashed_process
    reporter = Minitest::HeatReporter.new(@io, fail_fast: true)
    reporter.start
    reporter.record(unfinished_result)
    reporter.report

    assert_includes @io.string, 'result not reported'
    refute reporter.passed?
  end

  def test_verbose_names_a_test_that_was_not_announced
    reporter = Minitest::HeatReporter.new(@io, verbose: true)
    result = Minitest::Result.from(self.class.new('test_in_another_process'))
    result.time = 0.0
    result.source_location = [__FILE__, 1]

    reporter.prerecord(self.class, 'test_in_a_thread')
    reporter.record(result)
    reporter.prerecord(self.class, 'test_in_another_process')
    reporter.record(result)

    name = "#{self.class.name}#test_in_another_process = "
    assert_equal ["#{self.class.name}#test_in_a_thread = #{name}0.00 s = ·", "#{name}0.00 s = ·"],
                 @io.string.gsub(/\e\[[0-9;]*m/, '').lines(chomp: true)
  end

  private

  def unfinished_result
    error = RuntimeError.new('result not reported')
    error.set_backtrace([''])
    result = Minitest::Result.from(self.class.new('test_from_a_crashed_process'))
    result.source_location = [__FILE__, 1]
    result.failures << Minitest::UnexpectedError.new(error)
    result
  end
end
