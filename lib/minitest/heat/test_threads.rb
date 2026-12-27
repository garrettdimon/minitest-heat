# frozen_string_literal: true

module Minitest
  module Heat
    # Knows which threads are running tests, and ends Minitest's parallel ones when the run stops.
    #
    # An exception in one of Minitest's parallel threads also interrupts the main thread, where a
    #   second one would cut off the report. So once the run is stopping, only the thread that's
    #   stopping it can do that, and the others end after their current test. Tests running in
    #   parallel processes don't have this problem.
    class TestThreads
      def initialize
        @running_a_test = Set.new
        @parallel = Set.new
        @stopping = false
      end

      # The current thread is about to run a test. It ends here instead if the run is stopping.
      def test_started
        current = Thread.current
        # Minitest sets this only on its parallel threads
        @parallel << current if current.abort_on_exception
        end_if_stopping(current)
        @running_a_test << current
      end

      # The current thread finished its test. It ends here if the run is stopping.
      def test_finished
        current = Thread.current
        @running_a_test.delete(current)
        end_if_stopping(current)
      end

      # Each test starts and finishes in the same thread, though its name can change in between
      #
      # @return [Boolean] true if a test started and hasn't finished
      def running_a_test? = @running_a_test.any?

      # Lets every parallel thread except the current one finish its test and then ends it
      def stop_others
        @stopping = true
        others = @parallel.to_a - [Thread.current]
        others.each { |thread| thread.abort_on_exception = false }
      end

      private

      def end_if_stopping(thread)
        thread.exit if @stopping && @parallel.include?(thread)
      end
    end
  end
end
