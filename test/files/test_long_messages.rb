# frozen_string_literal: true

require_relative '../support/heat_activation'

# Run only in a subprocess, with one scenario selected by --name.
class LongMessagesTest < Minitest::Test
  def teardown
    raise "Cleanup failed:\n- upload.png" if name == 'test_two_errors'
  end

  def test_short_error
    raise 'Only one line'
  end

  def test_error_ending_with_a_newline
    raise "Only one line\n"
  end

  def test_two_errors
    raise "Validation failed:\n- Name is missing\n- Email is missing"
  end

  def test_dashes
    raise "Validation failed:\n---------------"
  end

  def test_long_line
    raise "#{'long ' * 60}the end"
  end
end
