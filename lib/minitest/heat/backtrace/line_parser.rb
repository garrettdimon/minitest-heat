# frozen_string_literal: true

require 'forwardable'

module Minitest
  module Heat
    class Backtrace
      # Represents a line from a backtrace to provide more convenient access to information about
      #   the relevant file and line number for displaying in test results
      module LineParser
        # Minitest shortens the backtrace of endless recursion to one copy of the lines that repeat:
        #
        #    +->> 1700 cycles of 5 lines:
        #    | test/tree_test.rb:7:in 'TreeTest#hop'
        #    |  +->> 4 cycles of 1 lines:
        #    |  | test/tree_test.rb:4:in 'TreeTest#walk'
        #    |  +-<<
        #    +-<<
        REPETITION_START = /\A \+->> (\d+) cycles of \d+ lines:\z/
        REPETITION_END = ' +-<<'
        REPETITION_PREFIX = /\A(?: \| )+/

        # The first colon in `<internal:kernel>:325:in 'Kernel#Integer'` is part of the path
        SEPARATOR = /(?<!\A<internal):/

        # Parses every line from a backtrace, including the ones Minitest shortened
        # @param entries [Array<String>] the backtrace's lines
        #
        # @return [Array<Location>] a location for each line that isn't one of Minitest's markers
        def self.read_all(entries)
          repetition = nil

          entries.filter_map do |entry|
            entry = entry.to_s

            if (count = entry[REPETITION_START, 1])
              repetition = Repetition.new(count.to_i)
              next
            end

            repetition = nil unless entry.match?(REPETITION_PREFIX)
            repetition ? read_repeated(entry, repetition) : read(entry)
          end
        end

        # Parses a line from a backtrace in order to convert it to usable components
        def self.read(raw_text, repetition: nil)
          return nil if raw_text.nil? || raw_text.empty? || raw_text == REPETITION_END

          raw_pathname, raw_line_number, raw_container = raw_text.to_s.split(SEPARATOR, 3)
          raw_container = raw_container&.sub(/\Ain [`']/, '')&.delete_suffix("'")

          ::Minitest::Heat::Location.new(
            pathname: raw_pathname,
            line_number: raw_line_number,
            container: raw_container,
            raw_text: raw_text,
            repetition: repetition
          )
        end

        # A loop within a loop has markers of its own. Only the outermost loop explains the crash.
        def self.read_repeated(entry, repetition)
          text = entry.sub(REPETITION_PREFIX, '')
          return if text == REPETITION_END || text.match?(REPETITION_START)

          read(text, repetition: repetition) if repetition.add?(text)
        end

        private_class_method :read_repeated
      end
    end
  end
end
