# frozen_string_literal: true

require 'test_helper'

class Minitest::Heat::Backtrace::LineParserParserTest < Minitest::Test
  def setup
    @filename = __FILE__
    @line_number = 23
    @container = 'method_name'
    backtrace_line = "#{@filename}:#{@line_number}:in `#{@container}'"

    @location = Minitest::Heat::Backtrace::LineParser.read(backtrace_line)
  end

  def test_parsing_extracts_pathname
    assert_equal Pathname(@filename).expand_path, @location.pathname
  end

  def test_parsing_extracts_line_number
    assert_equal @line_number, @location.line_number
  end

  def test_parsing_extracts_container
    assert_equal @container, @location.container
  end

  def test_parsing_preserves_namespaced_container
    location = Minitest::Heat::Backtrace::LineParser.read("#{@filename}:23:in `Example::Test#test_failure'")

    assert_equal 'Example::Test#test_failure', location.container
  end

  def test_parsing_handles_single_quoted_container
    location = Minitest::Heat::Backtrace::LineParser.read("#{@filename}:23:in 'Example::Test#test_failure'")

    assert_equal 'Example::Test#test_failure', location.container
  end

  def test_parsing_preserves_real_ruby_backtrace_label
    error = assert_raises(RuntimeError) { raise 'example failure' }
    location = Minitest::Heat::Backtrace::LineParser.read(error.backtrace.first)

    assert_equal error.backtrace_locations.first.label, location.container
  end

  def test_reading_the_lines_minitest_shortened
    locations = Minitest::Heat::Backtrace::LineParser.read_all(
      [
        ' +->> 10902 cycles of 1 lines:',
        " | #{@filename}:23:in 'TreeTest#down'",
        ' +-<<',
        "#{@filename}:9:in 'TreeTest#test_down'"
      ]
    )

    assert_equal [23, 9], locations.map(&:line_number)
    assert_equal [Pathname(@filename).expand_path], locations.map(&:pathname).uniq
    assert_equal(['repeats 10,902 times', ''], locations.map { |location| location.repetition.to_s })
  end

  # In Minitest's format, where one loop can hold another and a line can appear twice in a loop
  def test_reading_a_loop_within_a_loop
    locations = Minitest::Heat::Backtrace::LineParser.read_all(
      [
        ' +->> 1700 cycles of 6 lines:',
        " | #{@filename}:7:in 'TreeTest#hop'",
        " | #{@filename}:5:in 'TreeTest#walk'",
        ' |  +->> 4 cycles of 1 lines:',
        " |  | #{@filename}:4:in 'TreeTest#walk'",
        ' |  +-<<',
        " | #{@filename}:5:in 'TreeTest#walk'",
        ' +-<<',
        "#{@filename}:7:in 'TreeTest#hop'"
      ]
    )

    assert_equal [7, 5, 4, 7], locations.map(&:line_number)
    assert_equal [Pathname(@filename).expand_path], locations.map(&:pathname).uniq
    assert_equal 1, locations.take(3).map(&:repetition).uniq(&:object_id).size
    assert_equal 'part of a 3-line loop that repeats 1,700 times', locations.first.repetition.to_s
    assert_nil locations.last.repetition
  end

  def test_a_loop_ends_even_without_its_closing_line
    locations = Minitest::Heat::Backtrace::LineParser.read_all(
      [' +->> 9 cycles of 1 lines:', " | #{@filename}:23:in 'TreeTest#down'", nil, "#{@filename}:9:in 'TreeTest#test_down'"]
    )

    assert_equal(['repeats 9 times', ''], locations.map { |location| location.repetition.to_s })
  end

  def test_a_line_that_only_resembles_a_closing_line_is_kept
    line = 'app/views/index.html:12:in render +-<<'

    assert_equal [line], Minitest::Heat::Backtrace::LineParser.read_all([line]).map(&:raw_text)
  end

  def test_parsing_rubys_own_methods
    location = Minitest::Heat::Backtrace::LineParser.read("<internal:kernel>:325:in 'Kernel#Integer'")

    assert location.internal?
    assert_equal 325, location.line_number
    assert_equal 'Kernel#Integer', location.container
    refute @location.internal?
  end
end
