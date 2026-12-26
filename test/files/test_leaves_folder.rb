# frozen_string_literal: true

require_relative '../support/heat_activation'
require 'minitest/heat'
require 'tmpdir'

module LeavesFolder
  def self.go(delete: false)
    folder = Dir.mktmpdir
    Dir.chdir(folder)
    Dir.rmdir(folder) if delete
  end
end

LeavesFolder.go(delete: true) if ENV['HEAT_TEST_LEAVE_WHILE_LOADING']

# Run only in a subprocess, with the scenarios selected by --name.
class LeavesFolderTest < Minitest::Test
  parallelize_me! if ENV['HEAT_TEST_THREADS']

  # Minitest 6 renamed `test_order`
  def self.run_order = ENV['HEAT_TEST_THREADS'] ? :parallel : :sorted
  def self.test_order = run_order

  def test_1_changes = LeavesFolder.go
  def test_1_deletes = LeavesFolder.go(delete: true)

  def test_2_crash
    raise 'crashed after leaving'
  end

  def test_2_failure
    flunk 'failed after leaving'
  end

  # Only this test lowers the threshold, so runs without it keep the normal one on a busy machine
  def test_2_slow
    Minitest::Heat.configure { |config| config.slow_threshold = 0.0 }
  end
end
