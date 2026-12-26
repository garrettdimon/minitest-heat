# frozen_string_literal: true

require 'test_helper'
require 'fileutils'
require 'tmpdir'

class Minitest::Heat::LocationsTest < Minitest::Test
  def setup
    @project_dir = Dir.pwd
    @gem_dir = Gem.dir

    @test_location = ["#{@project_dir}/test/minitest/heat_test.rb", 23]
    @raw_backtrace = [
      "#{@project_dir}/lib/minitest/heat.rb:29:in `method_name'",
      "#{@project_dir}/test/minitest/heat_test.rb:27:in `other_method_name'",
      "#{@gem_dir}/gems/minitest-5.14.4/lib/minitest/test.rb:98:in `block (3 levels) in run'",
      "#{@gem_dir}/gems/minitest-5.14.4/lib/minitest/test.rb:195:in `capture_exceptions'",
      "#{@gem_dir}/gems/minitest-5.14.4/lib/minitest/test.rb:95:in `block (2 levels) in run'"
    ]

    @location = Minitest::Heat::Locations.new(@test_location, @raw_backtrace)
  end

  def test_can_be_initialized_without_backtrace
    location = Minitest::Heat::Locations.new(@test_location)
    refute location.backtrace.locations.any?
    assert_nil location.source_code
    refute_nil location.project.filename
    refute_nil location.test_failure.filename
    refute_nil location.final.filename
  end

  def test_knows_test_file_and_lines
    assert_equal 'heat_test.rb', @location.test_failure.filename
    assert_equal @location.test_definition.filename, @location.test_failure.filename
    assert_equal 23, @location.test_definition.line_number
    assert_equal 27, @location.test_failure.line_number
  end

  def test_knows_source_code_file_and_line
    assert_equal 'heat.rb', @location.source_code.filename
    assert_equal 29, @location.source_code.line_number
  end

  def test_knows_when_problem_is_in_source
    assert @location.proper_failure?
  end

  def test_knows_when_problem_is_in_test
    # Remove the project source line so the test is the last location
    @raw_backtrace.shift
    @location = Minitest::Heat::Locations.new(@test_location, @raw_backtrace)

    assert @location.backtrace.locations.any?
    assert @location.broken_test?
  end

  def test_backtrace_without_source_code_lines
    # Backtrace with only test and gem lines (no source code)
    test_only_backtrace = @raw_backtrace.drop(1)
    location = Minitest::Heat::Locations.new(@test_location, test_only_backtrace)

    assert_nil location.source_code
    refute_nil location.project.filename
    refute_nil location.test_failure.filename
    refute_nil location.final.filename
  end

  def test_backtrace_without_source_or_test_lines
    # Backtrace with only gem lines (no project files at all)
    gem_only_backtrace = @raw_backtrace.drop(2)
    location = Minitest::Heat::Locations.new(@test_location, gem_only_backtrace)

    assert_nil location.source_code
    refute_nil location.test_failure.filename
    refute_nil location.final.filename
  end

  def test_most_relevant_is_the_project_line_nearest_the_problem
    # The test's block raised while source code was yielding to it
    nearest = "#{@project_dir}/test/minitest/heat_test.rb:28:in `block in other_method_name'"
    location = Minitest::Heat::Locations.new(@test_location, [nearest, *@raw_backtrace])

    assert_equal 28, location.most_relevant.line_number
  end

  def test_most_relevant_falls_back_to_the_test_definition
    location = Minitest::Heat::Locations.new(@test_location, @raw_backtrace.drop(2))

    assert_same location.test_definition, location.most_relevant
  end

  # Only Ruby 3.3 and 3.4 list their own methods, and the label shouldn't depend on that
  def test_rubys_own_methods_do_not_hide_a_broken_test
    internal = "<internal:kernel>:325:in 'Kernel#Integer'"
    test_line = "#{@project_dir}/test/minitest/heat_test.rb:28:in 'method_name'"

    assert_predicate Minitest::Heat::Locations.new(@test_location, [internal, test_line]), :broken_test?
    refute_predicate Minitest::Heat::Locations.new(@test_location, [internal]), :broken_test?
  end

  def test_knows_the_failing_line_in_the_spec_that_defines_the_test
    with_spec_locations('spec/order_spec.rb') do |location|
      assert_equal 12, location.test_failure.line_number
      assert_predicate location, :broken_test?
    end
  end

  def test_only_the_spec_that_defines_the_test_is_a_test_file
    %w[app/product_spec.rb spec/spec_helper.rb].each do |file|
      with_spec_locations(file, 'spec/order_spec.rb') do |location|
        assert_equal ['order_spec.rb', 12], [location.test_failure.filename, location.test_failure.line_number]
        assert_equal File.basename(file), location.most_relevant.filename
        refute_predicate location, :broken_test?, file
      end
    end
  end

  # Finding it checks files on disk, and a later test can delete one before the report prints
  def test_remembers_the_failing_line
    with_spec_locations('test/generated_test.rb', 'spec/order_spec.rb') do |location|
      assert_predicate location, :broken_test?
      File.delete(location.test_failure.pathname)

      assert_predicate location, :broken_test?
    end
  end

  private

  # Yields the locations of a test on line 10 of `spec/order_spec.rb` that raised on line 12 of the
  # first file, called from line 12 of the others
  def with_spec_locations(*files)
    original_root = Minitest::Heat.project_root
    Dir.mktmpdir do |folder|
      Minitest::Heat.project_root = folder
      backtrace = files.map { |file| "#{create_file(folder, file)}:12:in 'call'" }

      yield Minitest::Heat::Locations.new([File.join(folder, 'spec/order_spec.rb'), 10], backtrace)
    end
  ensure
    Minitest::Heat.project_root = original_root
  end

  def create_file(folder, file)
    File.join(folder, file).tap do |path|
      FileUtils.mkdir_p(File.dirname(path))
      FileUtils.touch(path)
    end
  end
end
