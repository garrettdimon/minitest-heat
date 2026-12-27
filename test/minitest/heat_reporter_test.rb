# frozen_string_literal: true

require 'test_helper'
require 'minitest/heat_reporter'
require 'stringio'
require 'json'
require 'tmpdir'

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

  def test_remembers_the_starting_folder_until_the_report
    outside_a_run do
      2.times do
        in_folder do |folder|
          reporter = Minitest::HeatReporter.new(@io).tap(&:start)

          in_folder { assert_equal folder, Minitest::Heat.project_root }
          reporter.report
          in_folder { |other| assert_equal other, Minitest::Heat.project_root }
        end
      end
    end
  end

  def test_forgets_the_starting_folder_when_the_report_fails
    outside_a_run do
      in_folder do
        @reporter.start
        @reporter.define_singleton_method(:output_text) { raise 'broken pipe' }

        assert_raises(RuntimeError) { @reporter.report }
      end

      assert_equal Dir.pwd, Minitest::Heat.project_root
    end
  end

  def test_a_reporter_inside_a_run_leaves_the_remembered_folder_alone
    outside_a_run do
      root = Dir.pwd
      @reporter.start

      in_folder do
        Minitest::HeatReporter.new(@io).tap(&:start).report

        assert_equal root, Minitest::Heat.project_root
      end
    end
  end

  def test_starts_with_the_seed
    Minitest::HeatReporter.new(@io, seed: 12_345).start

    assert_equal "\n--seed=12345\n\n", @io.string
  end

  def test_starts_without_a_seed_line_when_there_is_no_seed
    @reporter.start

    assert_equal "\n\n", @io.string
  end

  def test_shares_the_stream_it_prints_to
    assert_same @io, @reporter.io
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

  def test_fail_fast_ends_a_parallel_thread_without_interrupting
    reporter = Minitest::HeatReporter.new(@io, fail_fast: true).tap(&:start)
    thread = Thread.new do
      Thread.current.abort_on_exception = true
      reporter.prerecord(self.class, 'test_in_a_thread')
      reporter.record(failed_result('test_in_a_thread'))
      Thread.current[:continued] = true
    end
    thread.join

    refute thread[:continued]
    refute reporter.passed?
  end

  def test_an_unfinished_run_is_reported_once_as_failed
    reporter = Minitest::HeatReporter.new(@io, heat_json: true).tap(&:start)
    _, stderr = capture_io { 2.times { reporter.report_unfinished_run } }

    assert_equal 'failed', JSON.parse(@io.string).fetch('status')
    assert_equal "The run ended before every test finished.\n", stderr
  end

  def test_an_unfinished_run_includes_a_result_still_being_recorded
    reporter = Minitest::HeatReporter.new(@io, heat_json: true).tap(&:start)
    recording = recording_slowly(reporter)
    capture_io { reporter.report_unfinished_run }
    recording.join

    assert_equal 1, JSON.parse(@io.string).fetch('statistics').fetch('failures')
  end

  def test_an_unfinished_run_is_reported_when_a_thread_crashes_during_the_wait
    reporter = Minitest::HeatReporter.new(@io, heat_json: true).tap(&:start)
    started = Queue.new
    crashing = Thread.new do
      Thread.current.abort_on_exception = true
      Thread.current.report_on_exception = false
      reporter.prerecord(self.class, 'test_crashes')
      started << true
      sleep 0.02
      raise 'thread crashed'
    end
    started.pop
    recording_slowly(reporter)
    capture_io { reporter.report_unfinished_run }

    assert_equal 'failed', JSON.parse(@io.string).fetch('status')
    assert_raises(RuntimeError) { crashing.join }
  end

  # As Minitest's `-Werror` option does
  def test_an_unfinished_run_is_reported_when_warnings_raise
    reporter = Minitest::HeatReporter.new(@io, heat_json: true).tap(&:start)
    reporter.define_singleton_method(:warn) { |*| raise 'warned' }
    capture_io { reporter.report_unfinished_run }

    assert_equal 'failed', JSON.parse(@io.string).fetch('status')
  end

  def test_a_run_that_never_started_is_not_reported
    @reporter.report_unfinished_run

    assert_empty @io.string
  end

  # A test's result always arrives, unless the run was interrupted
  def test_json_fails_when_an_announced_test_has_no_result
    status = json_status do |reporter|
      run_test(reporter, 'test_first')
      reporter.prerecord(self.class, 'test_second')
    end

    assert_equal 'failed', status
  end

  # Rails 7.1 doesn't announce tests in other processes, and records them from other threads
  def test_json_fails_when_only_an_unannounced_test_has_a_result
    status = json_status do |reporter|
      reporter.prerecord(self.class, 'test_first')
      Thread.new { reporter.record(build_result('test_second', time: 0.0)) }.join
    end

    assert_equal 'failed', status
  end

  def test_json_passes_when_threads_finish_out_of_order
    status = json_status do |reporter|
      run_test(reporter, 'test_first') { Thread.new { run_test(reporter, 'test_second') }.join }
    end

    assert_equal 'passed', status
  end

  def test_json_passes_when_no_test_is_announced
    assert_equal('passed', json_status { |reporter| reporter.record(build_result('test_first', time: 0.0)) })
  end

  # Minitest asks this partway through a run when someone presses Ctrl-T
  def test_passes_so_far_while_a_test_is_running
    @reporter.start
    @reporter.prerecord(self.class, 'test_first')

    assert @reporter.passed?
  end

  # Tests in threads finish out of order, and Rails 7.1 doesn't announce tests in other processes
  def test_verbose_names_every_result
    reporter = Minitest::HeatReporter.new(@io, verbose: true)
    reporter.prerecord(self.class, 'test_first')
    %w[test_second test_first].each { |name| reporter.record(build_result(name, time: 0.0)) }
    reporter.prerecord(self.class, 'test_third')
    reporter.record(build_result('test_third', time: 0.0))

    assert_equal ['test_first = test_second = 0.00 s = ·', 'test_first = 0.00 s = ·', 'test_third = 0.00 s = ·'],
                 @io.string.gsub("#{self.class.name}#", '').lines(chomp: true)
  end

  private

  # This suite's own reporter already remembers the folder
  def outside_a_run
    original = Minitest::Heat.project_root
    Minitest::Heat.project_root = nil
    yield
  ensure
    Minitest::Heat.project_root = original
  end

  def in_folder
    Dir.mktmpdir { |folder| Dir.chdir(folder) { yield Dir.pwd } }
  end

  def json_status
    io = StringIO.new
    reporter = Minitest::HeatReporter.new(io, heat_json: true).tap(&:start)
    yield reporter
    reporter.report

    JSON.parse(io.string).fetch('status')
  end

  def run_test(reporter, name)
    reporter.prerecord(self.class, name)
    yield if block_given?
    reporter.record(build_result(name, time: 0.0))
  end

  def build_result(name, time: nil)
    result = Minitest::Result.from(self.class.new(name))
    result.time = time
    result.source_location = [__FILE__, 1]
    result
  end

  def failed_result(name)
    result = build_result(name, time: 0.0)
    result.failures << Minitest::Assertion.new('failed')
    result
  end

  # Returns once another thread is partway through recording a failure
  def recording_slowly(reporter)
    reading = Queue.new
    failed = failed_result('test_slow_message')
    failed.failures.first.define_singleton_method(:message) do
      reading << true
      sleep 0.1
      'failed'
    end
    Thread.new { reporter.record(failed) }.tap { reading.pop }
  end

  def unfinished_result
    error = RuntimeError.new('result not reported')
    error.set_backtrace([''])
    result = build_result('test_from_a_crashed_process')
    result.failures << Minitest::UnexpectedError.new(error)
    result
  end
end
