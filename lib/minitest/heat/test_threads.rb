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
        @stopping = false
      end

      # The current thread is about to run a test. If the run is stopping, a parallel thread ends here
      #   instead. No other tests are left then, because Minitest runs the parallel ones last.
      def test_started
        Thread.exit if @stopping && parallel?

        @running_a_test << Thread.current
      end

      # The current thread finished its test
      def test_finished
        @running_a_test.delete(Thread.current)
      end

      # Each test starts and finishes in the same thread, though its name can change in between
      #
      # @return [Boolean] true if a test started and hasn't finished
      def running_a_test? = @running_a_test.any?

      # From now on, each parallel thread ends before its next test
      def stop
        @stopping = true
      end

      # Minitest sets `abort_on_exception` on its parallel threads
      #
      # @return [Boolean] true if the current thread is one of them
      def parallel? = Thread.current.abort_on_exception && Thread.current != Thread.main
    end
  end
end
