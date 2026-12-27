# frozen_string_literal: true

module Minitest
  module Heat
    # Knows which threads are running tests, and ends Minitest's parallel ones when the run stops.
    #
    # Minitest's parallel threads take tests from a queue until it's empty, and an exception in one
    #   also interrupts the main thread. So to stop the run, each one ends after its current test,
    #   and an exception in it no longer reaches the main thread, where it could cut off the report.
    class TestThreads
      def initialize
        @running_a_test = Set.new
        @parallel = Set.new
        @stopping = false
      end

      # The current thread is about to run a test. When the run is stopping, a parallel thread ends here
      #   instead, and the main thread interrupts the run.
      def test_started
        current = Thread.current
        # Minitest sets this only on its parallel threads
        @parallel << current if current.abort_on_exception
        end_if_stopping(current)
        raise Interrupt if @stopping && current == Thread.main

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

      # Ends each parallel thread after its current test
      def stop
        @stopping = true
        @parallel.to_a.each { |thread| thread.abort_on_exception = false }
      end

      private

      def end_if_stopping(thread)
        thread.exit if @stopping && @parallel.include?(thread)
      end
    end
  end
end
