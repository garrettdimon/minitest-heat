# frozen_string_literal: true

module Minitest
  module Heat
    # Knows which threads are running tests, and lets Minitest's parallel ones end when the run stops.
    #
    # Left alone, they take tests from a queue until it's empty. Each one ends itself between tests,
    #   because ending it from outside would run its test's cleanup while Heat is reporting.
    class TestThreads
      def initialize
        @running_a_test = Set.new
        @parallel = Set.new
        @stopping = false
      end

      # The current thread is about to run a test. A parallel thread ends here instead when the run is
      #   stopping. Minitest runs every other test before the parallel ones, so none of those are left.
      def test_started
        current = Thread.current
        # Minitest sets this on its parallel threads
        @parallel << current if current.abort_on_exception && current != Thread.main
        end_if_stopping(current)
        @running_a_test << current
      end

      # The current thread finished its test. A parallel thread ends here when the run is stopping.
      def test_finished
        current = Thread.current
        @running_a_test.delete(current)
        end_if_stopping(current)
      end

      # Each test starts and finishes in the same thread, though its name can change in between
      #
      # @return [Boolean] true if a test started and hasn't finished
      def running_a_test? = @running_a_test.any?

      # From now on, each parallel thread ends after its current test
      def stop
        @stopping = true
      end

      private

      def end_if_stopping(thread)
        thread.exit if @stopping && @parallel.include?(thread)
      end
    end
  end
end
