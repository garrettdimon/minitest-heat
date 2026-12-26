# frozen_string_literal: true

require 'forwardable'

module Minitest
  module Heat
    # Wrapper for Result to provide a more natural-language approach to result details
    class Issue
      extend Forwardable

      TYPES = %i[error broken failure skipped painful slow].freeze

      # # Long-term, these could be configurable so that people can determine their own thresholds of
      # # pain for slow tests
      # SLOW_THRESHOLDS = {
      #   slow: 1.0,
      #   painful: 3.0
      # }.freeze

      attr_reader :additional_failures,
                  :assertions,
                  :description,
                  :locations,
                  :message,
                  :test_class,
                  :test_identifier,
                  :execution_time,
                  :passed,
                  :error,
                  :skipped

      def_delegators :@locations, :backtrace, :test_definition_line, :test_failure_line

      # Extracts the necessary data from result. A test can fail more than once, such as when an
      #   assertion fails and then `teardown` raises. The most serious failure becomes the issue,
      #   and the others are attached to it.
      # @param result [Minitest::Result] the instance of Minitest::Result to examine
      #
      # @return [Issue] the instance of the issue to use for examining the result
      def self.from_result(result)
        failures = reported_failures(result)
        return from_failure(result, failures.first, description_of(failures.first)) unless failures.size > 1

        main, *additional = by_severity(failures).map do |failure, description|
          from_failure(result, failure, description || "#{failure.error.class}: message couldn't be read")
        end

        main.additional_failures.concat(additional)
        main
      end

      # Minitest counts a test that skips as skipped even when an assertion fails afterwards. Heat
      #   does too, so only an error makes the failures after a skip worth reporting.
      #
      # @return [Array<Minitest::Assertion>] the failures to report, in the order they happened
      def self.reported_failures(result)
        result.skipped? && !result.error? ? [result.failure] : result.failures
      end

      # @return [Array<Array>] each failure with its description, or with nil when it can't be read
      def self.by_severity(failures)
        failures
          .map { |failure| [failure, readable_description_of(failure)] }
          .sort_by.with_index { |(failure, description), index| [severity(failure, description), index] }
      end

      # @return [Integer] the failure's rank among a test's failures, with the most serious first
      def self.severity(failure, description)
        return 3 if failure.is_a?(Minitest::Skip)
        return 2 if description.nil?

        failure.is_a?(Minitest::UnexpectedError) ? 0 : 1
      end

      def self.from_failure(result, failure, description)
        error = failure.is_a?(Minitest::UnexpectedError)
        exception = error ? failure.error : failure

        new(
          assertions: result.assertions,
          test_location: result.source_location,
          test_class: result.klass,
          test_identifier: result.name,
          # A test has no time when it never ran, as in a parallel Rails process that crashed
          execution_time: result.time || 0.0,
          passed: failure.nil?,
          error: error,
          skipped: failure.is_a?(Minitest::Skip),
          description: description,
          message: error ? unexpected_error_message(exception, description) : description,
          backtrace: exception&.backtrace
        )
      end

      # @return [String] the whole message, with the class but not the backtrace of an exception
      def self.description_of(failure)
        return failure&.message unless failure.is_a?(Minitest::UnexpectedError)

        "#{failure.error.class}: #{Heat.utf8(failure.error.message)}"
      end

      # An exception's own `message` can raise. That mustn't hide the test's other failures.
      def self.readable_description_of(failure)
        description_of(failure)
      rescue StandardError
        nil
      end

      # Matches the format of `Minitest::UnexpectedError#message` without calling it. Minitest
      #   builds that message with a binary regular expression, which raises when the project path
      #   and the backtrace contain non-ASCII characters under a non-UTF-8 locale.
      # @param error [Exception] the exception wrapped by the unexpected error
      # @param description [String] the exception's class and message
      #
      # @return [String] the exception class, message, and filtered backtrace
      def self.unexpected_error_message(error, description)
        lines = (error.backtrace || []).map { |line| Heat.utf8(line) }
        backtrace = Minitest.filter_backtrace(lines).map { |line| line.gsub(minitest_base_pattern, '') }

        "#{description}\n    #{backtrace.join("\n    ")}"
      end

      # Minitest's pattern for the directory it loaded from, rebuilt as UTF-8 so it can match
      #   UTF-8 backtraces. Reusing it strips the same prefix as Minitest even if a test changes
      #   the working directory.
      #
      # @return [Regexp] the UTF-8 equivalent of `Minitest::UnexpectedError::BASE_RE`
      def self.minitest_base_pattern
        @minitest_base_pattern ||= Regexp.new(Heat.utf8(Minitest::UnexpectedError::BASE_RE.source))
      end

      # Creates an instance of Issue. In general, the `from_result` approach will be more convenient
      #   for standard usage, but for lower-level purposes like testing, the initializer provides3
      #   more fine-grained control
      # @param assertions: 1 [Integer] the number of assertions in the result
      # @param message: nil [String] exception if there is one
      # @param description: message [String] the message without an exception's backtrace
      # @param backtrace: [] [Array<String>] the array of backtrace lines from an exception
      # @param test_location: nil [Array<String, Integer>] the locations identifier for a test
      # @param test_class: nil [String] the class name for the test result's containing class
      # @param test_identifier: nil [String] the name of the test
      # @param execution_time: nil [Float] the time it took to run the test
      # @param passed: false [Boolean] true if the test explicitly passed, false otherwise
      # @param error: false [Boolean] true if the test raised an exception
      # @param skipped: false [Boolean] true if the test was skipped
      #
      # @return [type] [description]
      def initialize(assertions: 1, test_location: ['Unrecognized Test File', 1], backtrace: [], execution_time: 0.0, message: nil, description: message, test_class: nil, test_identifier: nil, passed: false, error: false, skipped: false)
        @message = Heat.utf8(message)
        @description = Heat.utf8(description)

        @assertions = Integer(assertions)
        @locations = Locations.new(test_location, backtrace&.map { |line| Heat.utf8(line) })

        @test_class = Heat.utf8(test_class)
        @test_identifier = Heat.utf8(test_identifier)
        @execution_time = Float(execution_time)

        @passed = passed
        @error = error
        @skipped = skipped

        @additional_failures = []
      end

      # Classifies different issue types so they can be categorized, organized, and prioritized.
      #   Primarily helps add some nuance to issue types. For example, an exception that arises from
      #   the project's source code is a genuine exception. But if the exception arose directly from
      #   the test, then it's more likely that there's just a simple syntax issue in the test.
      #   Similarly, the difference between a moderately slow test and a painfully slow test can be
      #   significant. A test that takes half a second is slow, but a test that takes 10 seconds is
      #   painfully slow and should get more attention.
      #
      # @return [Symbol] issue type for classifying issues and reporting
      def type # rubocop:disable Metrics/PerceivedComplexity
        if error? && in_test?
          :broken
        elsif error?
          :error
        elsif skipped?
          :skipped
        elsif !passed?
          :failure
        elsif passed? && painful? && !inherently_slow_path?
          :painful
        elsif passed? && slow? && !inherently_slow_path?
          :slow
        else
          :success
        end
      end

      # Determines if the issue is a proper 'hit' which is anything that doesn't pass or is slow.
      #   (Because slow tests still pass and wouldn't otherwise be considered an issue.)
      #
      # @return [Boolean] true if the test did not pass or if it was slower than its path allows
      def hit? = type != :success

      # The number, in seconds, for a test to be considered "slow"
      #
      # @return [Float] number of seconds after which a test is considered slow
      def slow_threshold = Minitest::Heat.configuration.slow_threshold

      # The number, in seconds, for a test to be considered "painfully slow"
      #
      # @return [Float] number of seconds after which a test is considered painfully slow
      def painfully_slow_threshold = Minitest::Heat.configuration.painfully_slow_threshold

      # Determines if a test should be considered slow by comparing it to the low end definition of
      #   what is considered slow.
      #
      # @return [Boolean] true if the test took longer to run than `slow_threshold`
      def slow? = execution_time >= slow_threshold && execution_time < painfully_slow_threshold

      # Determines if a test should be considered painfully slow by comparing it to the high end
      #   definition of what is considered slow.
      #
      # @return [Boolean] true if the test took longer to run than `painfully_slow_threshold`
      def painful? = execution_time >= painfully_slow_threshold

      # Determines if the issue is an exception that was raised from directly within a test
      #   definition. In these cases, it's more likely to be a quick fix.
      #
      # @return [Boolean] true if the final locations of the stacktrace was a test file
      def in_test? = locations.broken_test?

      # Determines if the issue is an exception that was raised from directly within the project
      #   codebase.
      #
      # @return [Boolean] true if the final locations of the stacktrace was a file from the project
      #   (as opposed to a dependency or Ruby library)
      def in_source? = locations.proper_failure?

      # Was the result a pass? i.e. Skips aren't passes or failures. Slows are still passes. So this
      #   is purely a measure of whether the test explicitly passed all assertions
      #
      # @return [Boolean] false for errors, failures, or skips, true for passes (including slows)
      def passed? = passed

      # Was there an exception that triggered a failure?
      #
      # @return [Boolean] true if there's an exception
      def error? = error

      # Was the test skipped?
      #
      # @return [Boolean] true if the test was explicitly skipped, false otherwise
      def skipped? = skipped

      # The more nuanced detail of the failure. If it's an error, digs into the exception. Otherwise
      #   uses the message from the result
      #
      # @return [String] a more detailed explanation of the issue
      # When there's an exception, use the first line from the exception message. Otherwise,  the
      #   message represents explanation for a test failure, and should be used in full
      def summary = error? ? first_line_of_exception_message : message

      # @return [Boolean] true if the summary leaves out part of an exception's message
      def summary_shortened? = summary.to_s.strip != description.to_s.strip

      # Returns the first line of an exception message when the issue is from a proper exception
      #   failure since exception messages can be long and cumbersome.
      #
      # @return [String] the first line of the exception message
      def first_line_of_exception_message
        return '' if message.nil? || message.empty?

        text = message.split("\n")[0].to_s

        text.size > exception_message_limit ? "#{text[0...exception_message_limit]}..." : text
      end

      def exception_message_limit = 200

      # Generates a hash representation for JSON serialization
      #
      # @return [Hash] issue data
      def to_h
        {
          type: type,
          test_class: test_class,
          test_name: test_identifier,
          execution_time: execution_time,
          assertions: assertions,
          message: message,
          test_location: locations.test_definition&.to_h,
          failure_location: failure_location_hash,
          additional_failures: additional_failures.map { |issue| issue.to_h.slice(:type, :message, :failure_location) }
        }
      end

      private

      def inherently_slow_path?
        path = locations.test_definition.relative_filename
        Minitest::Heat.configuration.inherently_slow_path?(path)
      end

      def failure_location_hash
        location = locations.most_relevant
        return nil if location.nil?
        return nil if location == locations.test_definition

        location.to_h
      end
    end
  end
end
