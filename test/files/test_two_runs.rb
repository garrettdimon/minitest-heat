# frozen_string_literal: true

# Runs the same failing tests twice in one process, stopping each time at the first failure.
ENV['MT_CPU'] = '2'
require_relative '../support/heat_activation'

module Minitest
  def self.plugin_fail_fast_init(options)
    options[:fail_fast] = true
  end

  load_plugins if VERSION.to_i < 6
  extensions.unshift('fail_fast')
end

class TwoRunsTest < Minitest::Test
  parallelize_me!

  8.times { |number| define_method("test_#{number}") { flunk } }
end

results = Array.new(2) { Minitest.run(['--quiet']) }
warn "passed: #{results.inspect}"
exit!
