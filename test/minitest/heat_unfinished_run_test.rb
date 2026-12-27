# frozen_string_literal: true

require 'test_helper'
require 'json'

# What Heat reports when something ends the run before Minitest asks for the report
class Minitest::HeatUnfinishedRunTest < Minitest::Test
  def setup
    @io = StringIO.new
    @reporter = Minitest::HeatReporter.new(@io, heat_json: true)
    @reporter.start
  end

  def test_an_unfinished_run_is_reported_once_as_failed
    _, stderr = capture_io { 2.times { @reporter.report_unfinished_run } }

    assert_equal 'failed', report.fetch('status')
    assert_equal "\nThe run ended before every test finished.\n", stderr
  end

  def test_an_unfinished_run_includes_a_result_still_being_recorded
    recording = recording_slowly
    capture_io { @reporter.report_unfinished_run }
    recording.join

    assert_equal 1, report.fetch('statistics').fetch('failures')
  end

  def test_other_threads_cannot_interrupt_the_report_of_an_unfinished_run
    recording_slowly
    ending = [-> { exit(0) }, -> { raise 'thread crashed' }].map do |action|
      Thread.new do
        Thread.current.abort_on_exception = true
        Thread.current.report_on_exception = false
        sleep 0.02
        action.call
      end
    end
    capture_io { @reporter.report_unfinished_run }

    assert_equal 'failed', report.fetch('status')
    assert(ending.none?(&:alive?))
  end

  def test_no_test_starts_while_an_unfinished_run_waits_to_report
    recording = recording_slowly
    next_test = Thread.new do
      Thread.current.abort_on_exception = true
      sleep 0.02
      @reporter.prerecord(self.class, 'test_next')
      Thread.current[:started] = true
    end
    capture_io { @reporter.report_unfinished_run }
    [recording, next_test].each(&:join)

    refute next_test[:started]
  end

  # Ending one would run its cleanup, and an `exit(0)` there could make the run pass
  def test_tests_in_other_threads_are_not_ended_partway
    started = Queue.new
    thread = Thread.new do
      Thread.current.abort_on_exception = true
      @reporter.prerecord(self.class, 'test_slow')
      started << true
      sleep
    end
    started.pop
    capture_io { @reporter.report_unfinished_run }

    assert_nil thread.join(0.02)
  ensure
    thread.kill
  end

  # As Minitest's `-Werror` option does
  def test_an_unfinished_run_is_reported_when_warnings_raise
    @reporter.define_singleton_method(:warn) { |*| raise 'warned' }
    capture_io { @reporter.report_unfinished_run }

    assert_equal 'failed', report.fetch('status')
  end

  def test_a_run_that_never_started_is_not_reported
    Minitest::HeatReporter.new(@io).report_unfinished_run

    assert_empty @io.string
  end

  private

  def report = JSON.parse(@io.string)

  # Returns once another thread is partway through recording a failure
  def recording_slowly
    reading = Queue.new
    failed = Minitest::Result.from(self.class.new('test_fails'))
    failed.time = 0.0
    failed.failures << Minitest::Assertion.new
    failed.failures.first.define_singleton_method(:message) do
      reading << true
      sleep 0.1
      'failed'
    end
    Thread.new { @reporter.record(failed) }.tap { reading.pop }
  end
end
