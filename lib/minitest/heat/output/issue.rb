# frozen_string_literal: true

module Minitest
  module Heat
    class Output
      # Formats issues to output based on the issue type
      class Issue
        attr_accessor :issue, :locations

        # @param issue [Heat::Issue] the issue to show
        # @param verbose [Boolean] true to show all of an exception's message
        # @param full_backtrace [Boolean] true to show every line of an exception's backtrace
        # @param rerun_command [String, nil] the command that runs a test when it's given a location
        def initialize(issue, verbose: false, full_backtrace: false, rerun_command: nil)
          @issue = issue
          @verbose = verbose
          @full_backtrace = full_backtrace
          @rerun_command = rerun_command
          @locations = issue.locations
        end

        def tokens
          case issue.type
          when :error, :broken  then exception_tokens
          when :failure         then failure_tokens
          when :skipped         then skipped_tokens
          when :painful, :slow  then slow_tokens
          end
        end

        # A shorter version for a failure that's listed beneath a more serious one
        def attached_tokens
          [
            newline_tokens,
            [[:muted, 'Also '], label_token(issue), spacer_token, *location_tokens],
            summary_tokens
          ]
        end

        private

        def exception_tokens
          [
            headline_tokens,
            test_location_tokens,
            summary_tokens,
            *backtrace_tokens,
            *additional_failures_tokens,
            *rerun_tokens,
            newline_tokens
          ]
        end

        def failure_tokens
          [
            headline_tokens,
            test_location_tokens,
            summary_tokens,
            *additional_failures_tokens,
            *rerun_tokens,
            newline_tokens
          ]
        end

        def skipped_tokens
          [
            headline_tokens,
            test_location_tokens,
            *([summary_tokens] if @verbose),
            *rerun_tokens,
            newline_tokens
          ]
        end

        def slow_tokens
          [
            headline_tokens,
            slowness_summary_tokens,
            newline_tokens
          ]
        end

        # The test's other failures, without their backtraces so a `teardown` that breaks many tests
        #   doesn't flood the output
        def additional_failures_tokens
          issue.additional_failures.flat_map { |failure| self.class.new(failure, verbose: @verbose).attached_tokens }
        end

        def rerun_tokens
          return [] unless @rerun_command

          [[[:muted, "#{@rerun_command} #{locations.test_definition.short}"]]]
        end

        def headline_tokens
          [label_token(issue), spacer_token, [:default, test_name(issue)]]
        end

        # Creates a display-friendly version of the test name with underscores removed and the
        #   first letter capitalized regardless of the formatt used for the test definition
        # @param issue [Issue] the issue to use to generate the test name
        #
        # @return [String] the cleaned up version of the test name
        def test_name(issue)
          test_prefix = 'test_'
          identifier = issue.test_identifier.to_s

          return 'Unknown test' if identifier.empty?

          if identifier.start_with?(test_prefix)
            identifier.delete_prefix(test_prefix).gsub('_', ' ').capitalize
          else
            identifier
          end
        end

        def label_token(issue)
          [issue.type, issue_label(issue.type)]
        end

        def test_name_and_class_tokens
          [[:default, issue.test_class], *test_location_tokens]
        end

        def test_location_tokens
          source_line = locations.test_failure.source_code.line
          [
            [:default, locations.test_definition.relative_filename],
            [:muted, ':'],
            [:default, locations.test_definition.line_number],
            arrow_token,
            [:default, test_failure_position],
            [:muted, "\n  #{source_line&.strip || '(source unavailable)'}"]
          ]
        end

        # The line number alone would read as a line in the test's own file
        def test_failure_position
          same_file = locations.test_failure.pathname == locations.test_definition.pathname

          same_file ? locations.test_failure.line_number : locations.test_failure.short
        end

        def location_tokens
          source_line = locations.most_relevant.source_code.line
          [
            [:default, locations.most_relevant.relative_filename],
            [:muted, ':'],
            [:default, locations.most_relevant.line_number],
            [:muted, "\n  #{source_line&.strip || '(source unavailable)'}"]
          ]
        end

        def source_tokens
          filename    = locations.project.filename
          line_number = locations.project.line_number
          source = Minitest::Heat::Source.new(filename, line_number: line_number)
          source_line = source.line

          [[:muted, " #{Output::SYMBOLS[:arrow]} `#{source_line&.strip || '(source unavailable)'}`"]]
        end

        def summary_tokens
          cleaned = (@verbose ? issue.description.to_s : issue.summary.to_s.delete_suffix('---------------')).strip
          tokens = [[:italicized, cleaned.empty? ? '(no details available)' : cleaned]]
          tokens << [:muted, "\n(shortened, run with --verbose for the rest)"] if issue.summary_shortened? && !@verbose
          tokens
        end

        def slowness_summary_tokens
          [
            [:bold, slowness(issue)],
            spacer_token,
            [:default, locations.test_definition.relative_path],
            [:default, locations.test_definition.filename],
            [:muted, ':'],
            [:default, locations.test_definition.line_number]
          ]
        end

        def slowness(issue)
          "#{issue.execution_time.round(2)}s"
        end

        def newline_tokens
          []
        end

        def spacer_token
          Output::TOKENS[:spacer]
        end

        def arrow_token
          Output::TOKENS[:muted_arrow]
        end

        def backtrace_tokens
          @backtrace_tokens ||= ::Minitest::Heat::Output::Backtrace.new(locations, full: @full_backtrace).tokens
        end

        # The string to use to describe the failure type when displaying results/
        # @param issue_type [Symbol] the symbol representing the issue's failure type
        #
        # @return [String] the display-friendly string describing the failure reason
        def issue_label(issue_type)
          case issue_type
          when :error   then 'Error'
          when :broken  then 'Broken Test'
          when :failure then 'Failure'
          when :skipped then 'Skipped'
          when :slow    then 'Passed but Slow'
          when :painful then 'Passed but Very Slow'
          when :passed  then 'Success'
          else 'Unknown'
          end
        end
      end
    end
  end
end
