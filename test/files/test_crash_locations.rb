# frozen_string_literal: true

require_relative '../support/heat_activation'
require_relative 'around_tests'

# Run only in a subprocess, with some of the tests selected by --name.
class CrashLocationsTest < Minitest::Test
  prepend AroundTests

  def setup
    raise 'no database' if name.start_with?('test_shared')

    super(1) if name == 'test_wrong_super'
  end

  def test_shared_first; end

  def test_shared_second; end

  def test_wrong_super; end

  def test_direct
    raise 'broke in the test'
  end

  def test_yielded
    with_order { raise 'broke in the block' }
  end

  def test_assertion
    with_order { assert_equal 1, 2 }
  end
end
