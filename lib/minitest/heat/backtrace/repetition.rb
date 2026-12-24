# frozen_string_literal: true

module Minitest
  module Heat
    class Backtrace
      # Lines that Minitest listed once because they repeat, as endless recursion does
      class Repetition
        # @param count [Integer] the number of times the lines repeat
        def initialize(count)
          @count = count
          @entries = Set.new
        end

        # @param entry [String] a line that repeats
        #
        # @return [self, nil] nil if the line is already part of the loop
        def add?(entry) = @entries.add?(entry) && self

        # @return [String] ex. 'repeats 10,900 times' or 'part of a 4-line loop that repeats 1,701 times'
        def to_s
          repeats = "repeats #{@count.to_s.gsub(/(\d)(?=(\d{3})+\z)/, '\1,')} times"

          @entries.one? ? repeats : "part of a #{@entries.size}-line loop that #{repeats}"
        end
      end
    end
  end
end
