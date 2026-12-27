# frozen_string_literal: true

module Minitest
  module Heat
    # Knows which threads are running tests, and ends Minitest's parallel ones when the run stops.
    #
    # Minitest's parallel threads take tests from a queue until it's empty, and an exception in one
    #   also interrupts the main thread, where it could cut off the report.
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
        # Minitest sets this only on its parallel threads
        @parallel << current if current.abort_on_exception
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

      # Lets each parallel thread finish its current test, and then ends it
      def stop
        @stopping = true
      end

      # Ends each parallel thread right away, partway through its test. The test's cleanup still runs,
      #   and an exception in it no longer reaches the main thread.
      def kill
        stop
        @parallel.to_a.each do |thread|
          thread.abort_on_exception = false
          thread.kill
        end
      end

      private

      def end_if_stopping(thread)
        thread.exit if @stopping && @parallel.include?(thread)
      end
    end
  end
end
