# frozen_string_literal: true

require_relative '../support/heat_activation'

# Run only in a subprocess, with some of the tests selected by --name.
class RecursionTest < Minitest::Test
  def test_one_method = down(1)

  def test_two_methods = ping(1)

  def test_ruby_method = Integer('x')

  private

  def down(depth) = down(depth + 1)

  def ping(depth) = pong(depth)

  def pong(depth) = ping(depth)
end
