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

  def test_a_parallel_thread_ends_before_its_next_test_once_the_run_stops
    thread = run_two_tests(parallel: true)

    assert thread[:finished_first]
    refute thread[:started_second]
    refute_predicate @test_threads, :running_a_test?
  end

  def test_other_threads_carry_on
    thread = run_two_tests(parallel: false)

    assert thread[:started_second]
  end

  def test_the_main_thread_is_never_parallel
    abort_on_exception = Thread.main.abort_on_exception
    Thread.main.abort_on_exception = true

    refute_predicate @test_threads, :parallel?
  ensure
    Thread.main.abort_on_exception = abort_on_exception
  end

  private

  # Stops the run while a thread is partway through the first test
  def run_two_tests(parallel:)
    Thread.new do
      Thread.current.abort_on_exception = parallel
      @test_threads.test_started
      @test_threads.stop
      @test_threads.test_finished
      Thread.current[:finished_first] = true
      @test_threads.test_started
      Thread.current[:started_second] = true
    end.join
  end
end
