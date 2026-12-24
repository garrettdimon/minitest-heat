# frozen_string_literal: true

require_relative 'backtrace/line_count'
require_relative 'backtrace/line_parser'
require_relative 'backtrace/repetition'

module Minitest
  module Heat
    # Wrapper for separating backtrace into component parts
    class Backtrace
      attr_reader :raw_backtrace

      # Creates a more flexible backtrace data structure by parsing the lines of the backtrace to
      #   extract specific subsets of lines for investigating the offending files and line numbers
      # @param raw_backtrace [Array] the array of lines from the backtrace
      #
      # @return [self]
      def initialize(raw_backtrace)
        @raw_backtrace = Array(raw_backtrace)
      end

      # Determines if the raw backtrace has values in it
      #
      # @return [Boolean] true if there's no backtrace or it's empty
      def empty? = raw_backtrace.empty?

      # All lines of the backtrace converted to Backtrace::LineParser's
      #
      # @return [Array<Location>] the full set of backtrace lines parsed as Location instances
      def locations
        return [] if raw_backtrace.nil?

        @locations ||= Backtrace::LineParser.read_all(raw_backtrace)
      end

      # The lines that ran inside the test, its `setup` or its `teardown`. Minitest calls all three
      #   from its own `minitest/test.rb`, so anything past that file ran around the test, such as a
      #   helper that wraps every test's `run`. When that file comes first, Minitest was called from
      #   inside the test, such as by a `setup` that calls `super` with arguments it doesn't take.
      #
      # @return [Array<Location>] the lines before Minitest's, or every line if there aren't any
      def inside_test
        @inside_test ||= begin
          raised_in_minitest = locations.take_while(&:minitest_test_file?)
          others = locations.drop(raised_in_minitest.size)

          raised_in_minitest + others.take_while { |location| !location.minitest_test_file? }
        end
      end

      # All entries from the backtrace within the project and sorted with the most recently modified
      #   files at the beginning
      #
      # @return [Array<Location>] the sorted backtrace lines from the project
      def recently_modified_locations = (@recently_modified_locations ||= project_locations.sort_by(&:mtime).reverse)

      # All entries from inside the test that are files within the project
      #
      # @return [Array<Location>] the backtrace lines from within the project
      def project_locations = (@project_locations ||= inside_test.select(&:project_file?))

      # All entries from the backtrace within the project tests
      #
      # @return [Array<Location>] the backtrace lines from within the tests
      def test_locations = (@test_locations ||= project_locations.select(&:test_file?))

      # All source code entries from the backtrace (i.e. excluding tests)
      #
      # @return [Array<Location>] the backtrace lines from within the source code
      def source_code_locations = (@source_code_locations ||= project_locations.select(&:source_code_file?))
    end
  end
end
