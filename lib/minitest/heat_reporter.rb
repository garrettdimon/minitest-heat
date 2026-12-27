# frozen_string_literal: true

require_relative 'heat'

module Minitest
  # Custom minitest reporter to proactively identify likely culprits in test failures by focusing on
  #   the files and line numbers with the most issues and that were most recently modified. It also
  #   visually emphasizes results based on the most significant problems.
  #   1. Errors - Anything that raised an exception could have significant ripple effects.
  #   2. Failures - Assuming no exceptions, these are kind of important.
  #   -- Everything else...
  #   3. Coverage (If using Simplecov) - If things are passing but coverage isn't up to par
  #   4. Skips - Don't want to skip tests.
  #   5. Slows (If everything good, but there's )
  # - Colorize the Output
  # - What files had the most errors?
  # - Show the most impacted areas first.
  # - Show lowest-level (most nested code) frist.
  #
  # Pulls from existing reporters:
  #   https://github.com/seattlerb/minitest/blob/master/lib/minitest.rb#L554
  #
  # Lots of insight from:
  #   http://www.monkeyandcrow.com/blog/reading_ruby_minitest_plugin_system/
  #
  # And a good example available at:
  #   https://github.com/adamsanderson/minitest-snail
  #
  # Pulls from minitest-color as well:
  #   https://github.com/teoljungberg/minitest-color/blob/master/lib/minitest/color_plugin.rb
  class HeatReporter < AbstractReporter
    # Stops the run after a failure with Rails' `--fail-fast`. When Rails runs tests in parallel
    # processes, it raises this again in each one that fails, and Ruby prints it as the process ends.
    # Without a backtrace, that's one line instead of a page for each failure.
    class FailFast < Interrupt
      def initialize(message = 'Stopped after a failure') = super

      def backtrace = []
    end

    attr_reader :output,
                :options,
                :timer,
                :results

    def initialize(io = $stdout, options = {})
      super()

      @options = options
      @recording_error = false
      @reported = false
      @unfinished = false
      @test_threads = Heat::TestThreads.new
      @recording = Mutex.new

      @timer =    Heat::Timer.new
      @results =  Heat::Results.new
      @output =   Heat::Output.new(io, verbose: options[:verbose], full_backtrace: full_backtrace?, rerun_command: rails_command)
    end

    # Other plugins ask Minitest's reporters for this so they print to the same place.
    #
    # @return [IO] where Heat prints
    def io = output.stream

    # Starts reporting on the run.
    def start
      @process_id = Process.pid
      @remembered_project_root = Heat.remember_project_root
      timer.start!

      return if json_output?

      # The seed comes first so it's still there when a run hangs or gets killed
      output.newline
      output.seed(options[:seed]) if options[:seed]
      output.newline
    end

    # About to start running a test. With `--verbose`, its name shows right away so it's clear which
    # test is running when one hangs.
    def prerecord(klass, name)
      @test_threads.test_started
      return unless verbose?

      @announced = [Heat.utf8(klass.name), Heat.utf8(name)]
      output.test_name(*@announced)
    end

    # Records a result, and then stops the run if it failed and Rails' `--fail-fast` is on.
    #
    # Minitest and Rails stop when a result raises an interrupt. In one of Minitest's parallel threads
    # it would leave Minitest unable to report, so those end quietly before their next test instead.
    def record(result)
      # Other threads can still be finishing tests when an early stop prints the report
      @recording.synchronize { record_issue(result) unless @reported }
      @test_threads.test_finished
      return unless stop_after?(result)

      @test_threads.stop
      raise FailFast unless @test_threads.parallel?
    end

    # Records the data from a result.
    #
    # Minitest::Result source:
    #   https://github.com/seattlerb/minitest/blob/f4f57afaeb3a11bd0b86ab0757704cb78db96cf4/lib/minitest.rb#L504
    def record_issue(result)
      # Convert a Minitest Result into an "issue" to more consistently expose the data needed to
      # adjust the failure output to the type of failure
      issue = Heat::Issue.from_result(result)

      # Note the number of assertions for the performance summary
      timer.increment_counts(issue.assertions)

      # Record the issue to show details later
      results.record(issue)

      # Show the marker (skip for JSON output)
      return if json_output?

      verbose? ? verbose_marker(issue) : output.marker(issue.type)
    rescue StandardError => e
      @recording_error = true
      display_exception_guidance(e)
    end

    def display_exception_guidance(exception)
      print_notice ''
      print_notice 'Sorry, but Minitest Heat encountered an exception recording an issue. Disabling Minitest Heat will get you back on track.'
      print_notice 'Please use the following exception details to submit an issue at https://github.com/garrettdimon/minitest-heat/issues'
      print_notice "#{exception.message}:"
      exception.backtrace.each do |line|
        print_notice "  #{line}"
      end
      print_notice ''
    end

    # Outputs the summary of the run.
    def report
      @reported = true
      timer.stop!
      print_notice "Nothing ran for filter: #{test_filter}" if empty_filtered_run?

      if json_output?
        output_json
      else
        output_text
      end
    ensure
      Heat.project_root = nil if @remembered_project_root
    end

    # Reports on the tests that ran when something ended the run before Minitest asked for the report,
    # such as a test that calls `exit`, a CI job being stopped, or a crash in a thread running tests.
    #
    # A process that a test forked can get here too, but only the one that started the run reports.
    def report_unfinished_run
      return if @reported || @process_id != Process.pid

      # No more tests start while this waits
      @test_threads.stop

      without_interruptions do
        # Waits for a result that's still being recorded
        @recording.synchronize do
          @unfinished = true
          print_notice "\nThe run ended before every test finished."
          report
        end
      end
    end

    # Whether to output JSON instead of human-readable text
    #
    # @return [Boolean] true if --heat-json flag was passed
    def json_output? = options[:heat_json]

    # Did this run pass?
    #
    # Before 5.26, Minitest relies on this alone to decide whether an interrupted run passed.
    def passed? = !(@reported && interrupted?) && !@recording_error && !results.problems? && !empty_filtered_run?

    private

    # When a test in a parallel thread crashes or calls `exit`, Ruby raises the same exception in the
    # main thread. That could cut off the report, and `exit(0)` would make the run look like it passed.
    def without_interruptions
      # Ctrl-C and a CI job's stop signal still get through
      Thread.handle_interrupt(Exception => :never, SignalException => :immediate) do
        yield
      ensure
        discard_interruptions
      end
    end

    # Ruby raises the exceptions it held back one at a time
    def discard_interruptions
      Thread.handle_interrupt(Exception => :immediate) { Thread.pass }
    rescue Exception # rubocop:disable Lint/RescueException
      retry
    end

    # Minitest's `-Werror` makes `warn` raise, which would lose the report
    def print_notice(message) = $stderr.puts(message) # rubocop:disable Style/StderrPuts

    # Minitest doesn't record the test it was running when it was interrupted. Before the report,
    # `passed?` can't count that, because Minitest also asks it mid-test when someone presses Ctrl-T.
    def interrupted? = @unfinished || @test_threads.running_a_test?

    def verbose? = options[:verbose] && !json_output?

    # Rails' `--backtrace` option asks for the complete backtrace, but not for whole messages
    def full_backtrace? = options[:verbose] || options[:full_backtrace]

    # Rails 7.1 and older don't announce the tests that ran in parallel processes, and tests in
    # threads finish out of order. Either way, the name is needed next to the result.
    def verbose_marker(issue)
      name = [issue.test_class, issue.test_identifier]

      output.test_name(*name) unless @announced == name
      output.execution_time(issue.execution_time)
      output.marker(issue.type)
      output.newline
      @announced = nil
    end

    # Doesn't use the issue because the run also has to stop when Heat couldn't record it
    #
    # After the run ends, Rails also records the tests that a crashed parallel process never ran.
    # They have no time. Nothing is left to stop then, and an interrupt would skip the report.
    def stop_after?(result)
      options[:fail_fast] && result.time && !Heat::Issue.reported_failures(result).all?(Minitest::Skip)
    end

    # The command that runs Rails tests, when they're running. Rails' plugin does the same check
    # because gems that only depend on railties have this class too.
    def rails_command
      return unless ENV['RAILS_ENV'] || ENV['RAILS_MINITEST_PLUGIN']

      ::Rails::TestUnitReporter.executable if defined?(::Rails::TestUnitReporter)
    end

    def test_filter = options[:include] || options[:filter]

    def empty_filtered_run? = test_filter && timer.test_count.zero? && !@unfinished

    def output_json
      require 'json'
      require 'time'
      output.stream.puts JSON.pretty_generate(json_results)
    end

    def json_results
      {
        version: '1.0',
        status: passed? ? 'passed' : 'failed',
        timestamp: Time.now.iso8601,
        seed: options[:seed],
        statistics: results.statistics,
        timing: timer.to_h,
        heat_map: results.heat_map.to_h,
        issues: results.issues_with_problems.map(&:to_h)
      }
    end

    def output_text
      # The list of individual issues and their associated details
      output.issues_list(results)

      # Display a short summary of the total issue counts for each category as well as performance
      # details for the test suite as a whole
      output.compact_summary(results, timer)

      # If there were issues, shows a short heat map summary of which files and lines were the most
      # common sources of issues
      output.heat_map(results)

      output.newline
      output.newline
    end
  end
end
