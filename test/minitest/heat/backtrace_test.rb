# frozen_string_literal: true

require 'test_helper'

class Minitest::Heat::BacktraceTest < Minitest::Test
  def setup
    project_dir = Dir.pwd
    runner = Minitest::Heat.minitest_test_path

    @source_code_line = "#{project_dir}/lib/minitest/heat.rb:29:in `method_name'"
    @test_line = "#{project_dir}/test/minitest/heat_test.rb:27:in `other_method_name'"

    @raw_backtrace = [
      @source_code_line,
      @test_line,
      "#{runner}:98:in `block (3 levels) in run'",
      "#{runner}:195:in `capture_exceptions'",
      "#{runner}:95:in `block (2 levels) in run'"
    ]
    @key_file = @raw_backtrace.first.split(':').first

    @backtrace = Minitest::Heat::Backtrace.new(@raw_backtrace)
  end

  def test_fails_gracefully_when_it_cannot_read_a_file
    @raw_backtrace = ["/file/does/not/exist.rb:5:in `capture_exceptions'"]
    @backtrace = Minitest::Heat::Backtrace.new(@raw_backtrace)

    refute_nil @backtrace.locations.first
  end

  def test_keeping_only_project_locations
    refute_equal @backtrace.locations, @backtrace.project_locations
    assert_equal @backtrace.locations.first, @backtrace.project_locations.first
    refute_equal @backtrace.locations.last, @backtrace.project_locations.last
  end

  def test_keeping_only_source_code_locations
    refute_equal @backtrace.locations, @backtrace.source_code_locations
    assert_equal @backtrace.locations.first, @backtrace.source_code_locations.first
    refute_equal @backtrace.locations.last, @backtrace.source_code_locations.last
  end

  def test_sorting_locations_by_modified_time
    # Ensure the first file was recently updated
    FileUtils.touch(@backtrace.locations.first.pathname)
    sorted_locations = @backtrace.project_locations.sort_by(&:mtime).reverse

    assert sorted_locations.first.mtime >= sorted_locations.last.mtime, "#{sorted_locations.first.mtime} was not greater than #{sorted_locations.last.mtime}"
    assert_equal sorted_locations, @backtrace.recently_modified_locations
  end

  def test_keeping_only_test_locations
    assert_equal 1, @backtrace.test_locations.size
    refute_equal @backtrace.project_locations, @backtrace.test_locations
  end

  # Such as a helper that wraps every test's `run`
  def test_leaves_out_lines_from_around_the_test
    backtrace = Minitest::Heat::Backtrace.new([*@raw_backtrace, @source_code_line])

    assert_equal 6, backtrace.locations.size
    assert_equal backtrace.locations.take(2), backtrace.inside_test
    assert_equal backtrace.locations.take(2), backtrace.project_locations
  end

  # Ruby blames the method that was called, so `super(1)` in a `setup` starts in Minitest's own file
  def test_keeps_the_line_that_called_minitest_with_the_wrong_arguments
    backtrace = Minitest::Heat::Backtrace.new([@raw_backtrace.last, *@raw_backtrace, @source_code_line])

    assert_equal backtrace.locations.take(3), backtrace.inside_test
    assert_equal backtrace.locations[1, 2], backtrace.project_locations
  end

  def test_keeps_lines_past_another_gems_file_with_the_same_name
    gem_line = "#{Gem.dir}/gems/example-1.0/lib/minitest/test.rb:5:in `call'"
    backtrace = Minitest::Heat::Backtrace.new([@source_code_line, gem_line, *@raw_backtrace.drop(1)])

    assert_equal backtrace.locations.take(3), backtrace.inside_test
  end

  # A background thread's backtrace never reaches Minitest
  def test_uses_every_line_when_none_are_from_minitest
    backtrace = Minitest::Heat::Backtrace.new([@source_code_line, @test_line])

    assert_equal backtrace.locations, backtrace.inside_test
  end

  def test_no_project_lines_when_only_a_gem_ran_inside_the_test
    gem_line = "#{Gem.dir}/gems/example-1.0/lib/example.rb:5:in `setup'"
    backtrace = Minitest::Heat::Backtrace.new([gem_line, *@raw_backtrace.drop(2), @source_code_line])

    assert_equal backtrace.locations.take(1), backtrace.inside_test
    assert_empty backtrace.project_locations
  end
end
