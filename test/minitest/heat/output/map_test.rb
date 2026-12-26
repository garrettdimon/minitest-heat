# frozen_string_literal: true

require 'test_helper'

class Minitest::Heat::Output::MapTest < Minitest::Test
  ISSUE_OPTIONS = {
    error: { error: true },
    failure: {},
    skipped: { skipped: true },
    painful: { passed: true, execution_time: 10.0 },
    slow: { passed: true, execution_time: 0.07 }
  }.freeze

  def setup
    @test_filename = "#{Dir.pwd}/test/minitest/heat/output/map_test.rb"
    @source_filename = "#{Dir.pwd}/test/files/source.rb"
    @location = [@test_filename, 1]
    @source_backtrace = [
      "#{@source_filename}:1:in `method_name'",
      "#{@test_filename}:1:in `other_method_name'"
    ]
  end

  def test_initialization
    results = build_results
    output_map = ::Minitest::Heat::Output::Map.new(results)

    assert_equal results, output_map.results
  end

  def test_tokens_returns_array
    results = build_results
    output_map = ::Minitest::Heat::Output::Map.new(results)

    tokens = output_map.tokens

    assert_instance_of Array, tokens
  end

  def test_tokens_for_empty_results
    results = ::Minitest::Heat::Results.new
    output_map = ::Minitest::Heat::Output::Map.new(results)

    tokens = output_map.tokens

    assert_instance_of Array, tokens
    assert_empty tokens
  end

  def test_tokens_for_results_with_failures
    results = build_results
    results.record(build_issue(passed: false))

    output_map = ::Minitest::Heat::Output::Map.new(results)
    tokens = output_map.tokens

    assert_instance_of Array, tokens
    assert tokens.any?
  end

  def test_tokens_for_results_with_errors
    results = build_results
    results.record(build_issue(error: true, backtrace: @source_backtrace))

    output_map = ::Minitest::Heat::Output::Map.new(results)
    tokens = output_map.tokens

    assert_instance_of Array, tokens
    assert tokens.any?
  end

  def test_tokens_for_results_with_multiple_issues
    results = build_results
    results.record(build_issue(passed: false))
    results.record(build_issue(error: true, backtrace: @source_backtrace))

    output_map = ::Minitest::Heat::Output::Map.new(results)
    tokens = output_map.tokens

    assert_instance_of Array, tokens
    assert tokens.any?
  end

  def test_tokens_contain_valid_token_tuples
    results = build_results
    results.record(build_issue(passed: false))

    output_map = ::Minitest::Heat::Output::Map.new(results)
    tokens = output_map.tokens

    tokens.each do |line_tokens|
      line_tokens.each do |token|
        next if token.nil? || token.empty?

        assert_instance_of Array, token
        assert_equal 2, token.length, "Token should be [style, content]: #{token.inspect}"
        assert_instance_of Symbol, token[0], "First element should be a symbol: #{token.inspect}"
      end
    end
  end

  def test_skips_not_shown_when_problems_exist
    results = build_results
    results.record(build_issue(passed: false))
    results.record(build_issue(skipped: true))

    output_map = ::Minitest::Heat::Output::Map.new(results)
    tokens = output_map.tokens

    # Should produce tokens (for the failure) even if skips exist
    assert tokens.any?
  end

  def test_names_tests_that_crashed_without_a_project_line
    assert_equal 2, map_text_for_two_gem_crashes.scan('output/map_test.rb:1 in test_method').size
  end

  def test_shows_a_test_whose_source_line_is_missing
    @location = [@test_filename, 1_000_000]

    assert_includes map_text_for_two_gem_crashes, '(source unavailable)'
  end

  def test_lists_a_failure_when_five_files_have_several_painfully_slow_tests
    text = map_text((1..5).to_h { |number| ["slow_#{number}.rb", [:painful] * 4] }.merge('failing.rb' => [:failure]))

    assert_includes text, 'failing.rb'
    refute_includes text, 'slow_'
    refute_includes text, 'more file'
  end

  def test_lists_a_failure_when_five_files_have_several_skips
    text = map_text((1..5).to_h { |number| ["skips_#{number}.rb", [:skipped] * 2] }.merge('failing.rb' => [:failure]))

    assert_includes text, 'failing.rb'
    refute_includes text, 'more file'
  end

  def test_lists_skips_when_five_files_have_several_painfully_slow_tests
    text = map_text((1..5).to_h { |number| ["slow_#{number}.rb", [:painful] * 4] }.merge('skipping.rb' => [:skipped]))

    assert_includes text, 'skipping.rb'
    refute_includes text, 'more file'
  end

  def test_lists_five_files_without_counting_more
    text = map_text((1..5).to_h { |number| ["failing_#{number}.rb", [:failure]] })

    assert_equal 5, text.scan('failing_').size
    refute_includes text, 'more file'
  end

  def test_counts_the_files_with_problems_that_are_not_listed
    failing = (1..6).to_h { |number| ["failing_#{number}.rb", [:failure]] }

    assert_equal 5, map_text(failing).scan('failing_').size
    assert_includes map_text(failing), '(1 more file with problems)'
  end

  def test_lists_the_worst_files_when_there_are_too_many
    failing = (1..6).to_h { |number| ["failing_#{number}.rb", [:failure]] }
    text = map_text(failing.merge('error.rb' => [:error], 'skipping.rb' => [:skipped]))

    assert_includes text, 'error.rb'
    assert_includes text, '(2 more files with problems)'
  end

  def test_counts_the_files_that_are_not_listed_when_the_run_passes
    assert_includes map_text((1..6).to_h { |number| ["slow_#{number}.rb", [:slow]] }), '(1 more file)'
    assert_includes map_text((1..7).to_h { |number| ["skips_#{number}.rb", [:skipped]] }), '(2 more files)'
  end

  def test_ranks_files_by_failures_alone_when_there_are_any
    { skipped: 4, painful: 9 }.each do |type, count|
      text = map_text('mixed.rb' => [:failure, *[type] * count], 'failing.rb' => [:failure] * 3)

      assert_operator text.index('failing.rb'), :<, text.index('mixed.rb'), type
    end
  end

  def test_leaves_skips_out_of_repeated_lines_when_there_are_failures
    assert_equal 0, map_text('mixed.rb' => %i[failure skipped]).scan('triggered from').size
    assert_equal 2, map_text('mixed.rb' => %i[failure error skipped]).scan('  ➜ ').size
  end

  def test_ranks_files_by_skips_alone_when_nothing_failed
    text = map_text('mixed.rb' => [:skipped, *[:painful] * 3], 'skipping.rb' => [:skipped] * 2)

    assert_operator text.index('skipping.rb'), :<, text.index('mixed.rb')
    assert_equal 2, text.scan('  ➜ ').size
  end

  def test_ranks_slow_files_when_nothing_failed_or_skipped
    text = map_text('slow.rb' => [:slow] * 3, 'painful.rb' => [:painful])

    assert_operator text.index('painful.rb'), :<, text.index('slow.rb')
  end

  def test_orders_equal_files_by_path_whatever_else_they_have
    files = { 'c.rb' => %i[failure skipped skipped], 'a.rb' => [:failure], 'b.rb' => %i[failure painful] }

    files.to_a.permutation.each do |order|
      assert_equal %w[a.rb b.rb c.rb], map_text(order.to_h).scan(/[abc]\.rb/)
    end
  end

  def test_other_issues_do_not_decide_which_equal_file_is_left_out
    failing = (1..5).to_h { |number| ["failing_#{number}.rb", [:failure]] }
    text = map_text({ 'last.rb' => [:failure, *[:skipped] * 4] }.merge(failing))

    assert_equal 5, text.scan('failing_').size
    refute_includes text, 'last.rb'
  end

  private

  # @param types_by_file [Hash] each file name with the types of its tests, such as `[:failure]`
  def map_text(types_by_file)
    results = ::Minitest::Heat::Results.new
    types_by_file.each do |file, types|
      types.each { |type| results.record(issue_of_type(type, file)) }
    end

    ::Minitest::Heat::Output::Map.new(results).tokens.flatten(1).map(&:last).join
  end

  def issue_of_type(type, file)
    build_issue(**ISSUE_OPTIONS.fetch(type), test_location: ["#{Dir.pwd}/#{file}", 1])
  end

  def map_text_for_two_gem_crashes
    results = build_results
    2.times { results.record(build_issue(error: true, backtrace: ["#{Gem.dir}/gems/example-1.0/example.rb:5:in `setup'"])) }

    ::Minitest::Heat::Output::Map.new(results).tokens.flatten(1).map(&:last).join
  end
end
