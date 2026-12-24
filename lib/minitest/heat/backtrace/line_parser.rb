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

        # Ruby's own methods don't have a file, such as `<internal:kernel>:325:in 'Kernel#Integer'`
        INTERNAL_PATH = /\A<internal:[^>]*>/

        # Parses every line from a backtrace, including the ones Minitest shortened
        # @param entries [Array<String>] the backtrace's lines
        #
        # @return [Array<Location>] a location for each line that isn't one of Minitest's markers
        def self.read_all(entries)
          repetition = nil

          entries.filter_map do |entry|
            if (count = entry.to_s[REPETITION_START, 1])
              repetition = Repetition.new(Integer(count))
              nil
            elsif entry == REPETITION_END
              repetition = nil
            else
              repetition ? read_repeated(entry, repetition) : read(entry)
            end
          end
        end

        # Parses a line from a backtrace in order to convert it to usable components
        def self.read(raw_text, repetition: nil)
          return nil if raw_text.nil? || raw_text.empty?

          raw_pathname, raw_line_number, raw_container = split(raw_text.to_s)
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

          repetition.add(text)
          read(text, repetition: repetition)
        end

        def self.split(text)
          internal_path = text[INTERNAL_PATH]
          return text.split(':', 3) unless internal_path

          [internal_path, *text.delete_prefix("#{internal_path}:").split(':', 2)]
        end

        private_class_method :read_repeated, :split
      end
    end
  end
end
