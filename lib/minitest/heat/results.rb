# frozen_string_literal: true

module Minitest
  module Heat
    # A collection of test failures
    class Results
      attr_reader :issues, :heat_map

      def initialize
        @issues = []
        @problems = false
        @heat_map = Heat::Map.new
      end

      # Logs an issue to the results for later reporting
      # @param issue [Issue] the issue generated from a given test result
      #
      # @return [type] [description]
      def record(issue)
        # Comes first so that an interrupt right after it can't make a failing run pass
        @problems = true if %i[error broken failure].include?(issue.type)

        # Record everything—even if it's a success
        @issues.push(issue)

        # If it's not a genuine problem, we're done here...
        return unless issue.hit?

        # ...otherwise update the heat map
        update_heat_map(issue)
        issue.additional_failures.each { |failure| update_heat_map(failure) unless failure.skipped? }
      end

      def update_heat_map(issue)
        # For heat map purposes, only the project backtrace lines are interesting
        pathname, line_number = issue.locations.project.to_a

        # A backtrace is only relevant for exception-generating issues (i.e. errors), not slows or skips
        # However, while assertion failures won't have a backtrace, there can still be repeated line
        # numbers if the tests reference a shared method with an assertion in it. So in those cases,
        # the backtrace is simply the test definition
        test_definition = issue.locations.test_definition
        # With errors, JSON shows the original, so only the map's copy gets the test's name
        test_definition = test_definition.dup if issue.error?
        test_definition.raw_container = issue.test_identifier

        # With failures, the test definition is the most granular backtrace equivalent
        backtrace = issue.error? ? issue.locations.backtrace.project_locations : [test_definition]

        @heat_map.add(pathname, line_number, issue.type, backtrace: backtrace, test_definition: test_definition)
      end

      # Minitest also asks this partway through a run, such as when someone presses Ctrl-T. The
      #   lists below can't answer it because they're only filled once.
      def problems? = @problems

      def errors
        @errors ||= select_issues(:error)
      end

      def brokens
        @brokens ||= select_issues(:broken)
      end

      def failures
        @failures ||= select_issues(:failure)
      end

      def skips
        @skips ||= select_issues(:skipped)
      end

      def painfuls
        @painfuls ||= select_issues(:painful).sort_by(&:execution_time).reverse
      end

      def slows
        @slows ||= select_issues(:slow).sort_by(&:execution_time).reverse
      end

      # Returns count statistics by issue type
      #
      # @return [Hash] counts for each issue type
      def statistics
        {
          total: issues.size,
          errors: errors.size,
          broken: brokens.size,
          failures: failures.size,
          skipped: skips.size,
          painful: painfuls.size,
          slow: slows.size
        }
      end

      # Returns all issues that are not successes
      #
      # @return [Array<Issue>] issues that represent problems (errors, failures, skips, slow)
      def issues_with_problems
        issues.select(&:hit?)
      end

      # Generates a hash representation for JSON serialization
      #
      # @return [Hash] results data
      def to_h
        {
          statistics: statistics,
          heat_map: heat_map.to_h,
          issues: issues_with_problems.map(&:to_h)
        }
      end

      private

      def select_issues(issue_type)
        issues.select { |issue| issue.type == issue_type }
      end
    end
  end
end
