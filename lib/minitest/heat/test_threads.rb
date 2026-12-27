# frozen_string_literal: true

module Minitest
  module Heat
    # Knows which threads are running tests, and ends Minitest's parallel ones when the run stops.
    #
    # Left alone, they take tests from a queue until it's empty.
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

      # Lets each parallel thread finish its current test, and then ends it
      def stop
        @stopping = true
      end

      # Ends each parallel thread right away, partway through its test
      def kill
        stop
        @parallel.to_a.each(&:kill)
      end

      # Tests that never ran stay queued when threads end early. If this process ran tests again, its
      #   threads would end without running any, and the run would pass. A new executor starts empty.
      def replace_executor
        return unless @stopping && @parallel.any?

        executor = Minitest.parallel_executor
        if executor.respond_to?(:parallelize_with) # Rails
          Minitest.parallel_executor = executor.class.new(size: executor.size, with: executor.parallelize_with, threshold: executor.threshold)
        elsif executor.instance_of?(Minitest::Parallel::Executor)
          Minitest.parallel_executor = executor.class.new(executor.size)
        end
      end

      private

      def end_if_stopping(thread)
        thread.exit if @stopping && @parallel.include?(thread)
      end
    end
  end
end
