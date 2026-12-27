# frozen_string_literal: true

require_relative '../support/heat_activation'

module Rails
  # Stands in for the parts of Rails' reporter that Heat replaces: it prints each failure as it
  # happens, and stops the run for `--fail-fast`.
  class TestUnitReporter < Minitest::StatisticsReporter
    def self.executable = 'bin/rails test'

    def record(result)
      super
      io.puts "Rails printed: #{result.failure}" if result.failure
      raise Interrupt if options[:fail_fast] && result.failure && !result.skipped?
    end
  end
end

module Minitest
  def self.plugin_stand_in_options(opts, options)
    opts.on('--fail-fast') { options[:fail_fast] = true }
    opts.on('--backtrace') { options[:full_backtrace] = true }
  end

  def self.plugin_stand_in_init(options)
    reporter.reporters.reject! { |reporter| reporter.is_a?(ProgressReporter) }
    reporter << ::Rails::TestUnitReporter.new(options[:io], options)
  end

  # Minitest 5 only looks for plugins, such as Heat, while this list is empty
  load_plugins if VERSION.to_i < 6
  extensions.unshift('stand_in')
end

# Gives other threads time to fail once the run is stopping
module SlowReport
  def report
    sleep 0.1
    super
  end
end
Minitest::HeatReporter.prepend(SlowReport) if ENV['HEAT_TEST_THREADS']

# Run only in a subprocess, with the scenarios selected by --name.
class RailsReporterTest < Minitest::Test
  # An exception whose message raises can't be recorded
  class UnprintableError < StandardError
    def message = raise('no message')
  end

  parallelize_me! if ENV['HEAT_TEST_THREADS']

  # Minitest 6 renamed `test_order`
  def self.run_order = :sorted
  def self.test_order = run_order

  # Stands in for a database connection problem that ends a thread, not just its test
  def run
    return super unless ENV['HEAT_TEST_CRASHES'] && name.match?(/together_[1-7]/)

    sleep 0.1
    super
    raise 'thread crashed'
  end

  # Gives Minitest time to hand out every test and wait for the threads
  def setup
    sleep 0.05 if ENV['HEAT_TEST_THREADS']
  end

  def teardown
    raise 'teardown broke' if name.end_with?('skip_then_error')

    assert_equal 1, 2 if name.end_with?('skip_then_assertion')
  end

  def test_1_passes = assert(true)
  def test_2_failure = assert_equal(1, 2)
  def test_2_long_error = raise("first line\nsecond line")
  def test_2_skip = skip('not ready')
  def test_2_skip_then_assertion = skip('not ready')
  def test_2_skip_then_error = skip('not ready')
  def test_2_unprintable = raise(UnprintableError)
  def test_2_exit = exit(0)
  def test_2_fork = Process.wait(fork { Minitest.allow_fork = true })
  def test_2_terminated = Process.kill('TERM', Process.pid) && sleep(5)
  def test_3_last = assert(true)

  # End the run one after another in different threads, so some do while the report is starting
  4.times do |number|
    define_method("test_2_exits_#{number}") do
      sleep(number * 0.04)
      exit(0)
    end
  end

  # Fail one after another in different threads, so some fail while the report is starting
  8.times do |number|
    define_method("test_2_together_#{number}") do
      sleep(number * 0.02)
      flunk("together #{number}")
    end
  end
end
