# frozen_string_literal: true

require 'test_helper'

class Minitest::Heat::TestThreadsTest < Minitest::Test
  def setup
    @test_threads = Minitest::Heat::TestThreads.new
  end

  def test_knows_when_a_test_is_running
    refute_predicate @test_threads, :running_a_test?

    @test_threads.test_started
    assert_predicate @test_threads, :running_a_test?

    @test_threads.test_finished
    refute_predicate @test_threads, :running_a_test?
  end

  def test_ends_other_parallel_threads_after_their_test
    thread = in_thread_during_a_test(parallel: true) { @test_threads.stop }

    refute thread[:continued]
    refute_predicate @test_threads, :running_a_test?
  end

  def test_ends_a_parallel_thread_before_its_first_test
    @test_threads.stop
    thread = Thread.new do
      Thread.current.abort_on_exception = true
      @test_threads.test_started
      Thread.current[:continued] = true
    end
    thread.join

    refute thread[:continued]
  end

  def test_kill_ends_parallel_threads_during_their_test
    started = Queue.new
    thread = Thread.new do
      Thread.current.abort_on_exception = true
      @test_threads.test_started
      started << true
      sleep
    end
    started.pop
    @test_threads.kill

    assert thread.join(5)
  end

  def test_never_ends_the_main_thread
    abort_on_exception = Thread.main.abort_on_exception
    Thread.main.abort_on_exception = true
    @test_threads.test_started
    @test_threads.stop
    @test_threads.test_finished

    assert_predicate Thread.main, :alive?
  ensure
    Thread.main.abort_on_exception = abort_on_exception
  end

  def test_leaves_threads_that_minitest_did_not_start
    thread = in_thread_during_a_test(parallel: false) { @test_threads.kill }

    assert thread[:continued]
  end

  # Takes the same arguments as Rails' executor
  class RailsExecutor
    attr_reader :size, :parallelize_with, :threshold

    def initialize(size:, with:, threshold:)
      @size = size
      @parallelize_with = with
      @threshold = threshold
    end
  end

  def test_replaces_the_executor_after_ending_threads
    executors = [Minitest::Parallel::Executor.new(3), RailsExecutor.new(size: 3, with: :threads, threshold: 5)]
    in_thread_during_a_test(parallel: true) { @test_threads.stop }

    executors.each do |executor|
      replacement = executor_after_replacing(executor)

      refute_same executor, replacement
      assert_equal 3, replacement.size
    end
  end

  def test_keeps_the_executor_when_no_thread_ended
    executor = Minitest::Parallel::Executor.new(3)
    in_thread_during_a_test(parallel: true) { @test_threads.running_a_test? }

    assert_same executor, executor_after_replacing(executor)
  end

  private

  def executor_after_replacing(executor)
    original = Minitest.parallel_executor
    Minitest.parallel_executor = executor
    @test_threads.replace_executor
    Minitest.parallel_executor
  ensure
    Minitest.parallel_executor = original
  end

  # Yields while the thread is partway through a test, then waits for the thread to end
  def in_thread_during_a_test(parallel:)
    started = Queue.new
    finish = Queue.new
    thread = Thread.new do
      Thread.current.abort_on_exception = parallel
      @test_threads.test_started
      started << true
      finish.pop
      @test_threads.test_finished
      Thread.current[:continued] = true
    end

    started.pop
    yield
    finish << true
    thread.join
  end
end
