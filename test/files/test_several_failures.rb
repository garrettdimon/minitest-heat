# frozen_string_literal: true

require_relative '../support/heat_activation'

# Run only in a subprocess, with one scenario selected by --name.
class SeveralFailuresTest < Minitest::Test
  class UnprintableError < StandardError
    def message
      raise 'exception message formatting failed'
    end
  end

  def teardown
    case name
    when /then_error/ then raise 'teardown broke'
    when /then_unprintable/ then raise UnprintableError
    when /then_assertion/ then assert_equal 0, 1, 'teardown assertion'
    end
  end

  def test_assertion_then_error
    assert_equal 1, 2
  end

  def test_error_then_error
    raise 'test broke'
  end

  def test_skip_then_error
    skip 'not ready'
  end

  def test_skip_then_assertion
    skip 'not ready'
  end

  def test_assertion_then_unprintable
    assert_equal 1, 2
  end

  def test_skip_then_unprintable
    skip 'not ready'
  end
end
