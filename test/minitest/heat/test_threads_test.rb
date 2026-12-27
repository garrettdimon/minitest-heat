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

    refute thread.abort_on_exception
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

  def test_kill_ends_parallel_threads_even_when_their_cleanup_fails
    started = Queue.new
    thread = Thread.new do
      Thread.current.abort_on_exception = true
      Thread.current.report_on_exception = false
      @test_threads.test_started
      started << true
      sleep
    ensure
      raise 'cleanup failed'
    end
    started.pop
    @test_threads.kill

    assert_raises(RuntimeError) { thread.join(5) }
    refute thread.abort_on_exception
  end

  def test_leaves_threads_that_minitest_did_not_start
    thread = in_thread_during_a_test(parallel: false) { @test_threads.kill }

    assert thread[:continued]
  end

  private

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
