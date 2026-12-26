# frozen_string_literal: true

require 'test_helper'
require 'tmpdir'

# Draws crashes from a small project in a temporary folder, with stand-ins for the gems it uses.
class Minitest::Heat::Output::BacktraceTest < Minitest::Test
  GEMS = %w[alpha beta gamma delta epsilon].freeze
  LoadedSpec = Struct.new(:full_gem_path)

  def setup
    @original_directory = Dir.pwd
    @original_root = Minitest::Heat.project_root
    @root = File.realpath(Dir.mktmpdir)
    @project = "#{@root}/project"
    @replaced_specs = Gem.loaded_specs.slice(*GEMS)

    GEMS.each do |name|
      write("#{@root}/gems/#{name}-1.0/lib/#{name}.rb", [])
      Gem.loaded_specs[name] = LoadedSpec.new("#{@root}/gems/#{name}-1.0")
    end
    write("#{@project}/app/order.rb", (1..20).map { |number| "order(#{number})" })
    write("#{@project}/test/order_test.rb", (1..20).map { |number| "check(#{number})" })
    modified("#{@project}/app/order.rb", 100)
    Dir.chdir(@project)
    Minitest::Heat.project_root = @project
  end

  def teardown
    Dir.chdir(@original_directory)
    Minitest::Heat.project_root = @original_root
    GEMS.each { |name| Gem.loaded_specs.delete(name) }
    Gem.loaded_specs.merge!(@replaced_specs)
    FileUtils.remove_entry(@root)
  end

  def test_points_to_the_nearest_project_line_with_gems_as_context
    assert_drawn(<<~TEXT, gem_line('alpha', 3), gem_line('beta', 4), app(5), gem_line('gamma', 6), app(7), test_line(9), runner)
      alpha: alpha.rb:3 in Alpha#call
      via beta
      app/order.rb:5 in Order#call ➜ `order(5)` ◂
      via gamma
      app/order.rb:7 in Order#call ➜ `order(7)`
      test/order_test.rb:9 in OrderTest#test_call ➜ `check(9)` · Most Recently Modified File
    TEXT
  end

  def test_marks_only_the_nearest_line_in_red
    tokens = output(app(5), test_line(9)).tokens

    assert_equal([[:error, ' ◂']], tokens.flatten(1).select { |token| token.first == :error })
    assert_equal [:error, ' ◂'], tokens.first.last
  end

  # Tools such as Reviewer read the files to run again from lines that start with a path
  def test_starts_the_nearest_line_with_its_path
    assert_match(%r{\A\s+app/order\.rb:5 }, drawn(app(5), test_line(9)).first)
  end

  def test_shows_a_crash_in_the_test_itself_once
    assert_drawn("test/order_test.rb:9 in OrderTest#test_call ➜ `check(9)` ◂\n", test_line(9), runner)
  end

  def test_names_rubys_own_code
    library = "#{RbConfig::CONFIG['rubylibdir']}/set.rb"
    library = "#{RbConfig::CONFIG['rubylibdir']}/uri.rb" unless File.exist?(library)

    assert_equal '  ruby: kernel:325 in Kernel#Integer', drawn("<internal:kernel>:325:in 'Kernel#Integer'", test_line(9)).first
    assert_equal "  ruby: #{File.basename(library)}:2 in Some#method", drawn("#{library}:2:in 'Some#method'", test_line(9)).first
  end

  def test_leaves_ruby_and_the_gem_that_raised_out_of_the_gems_that_follow_it
    ruby = "<internal:kernel>:187:in 'Kernel#loop'"

    assert_drawn(<<~TEXT, gem_line('alpha', 3), gem_line('alpha', 4), ruby, app(5), ruby, app(6), gem_line('alpha', 7), test_line(9))
      alpha: alpha.rb:3 in Alpha#call
      app/order.rb:5 in Order#call ➜ `order(5)` ◂
      app/order.rb:6 in Order#call ➜ `order(6)`
      via alpha
      test/order_test.rb:9 in OrderTest#test_call ➜ `check(9)` · Most Recently Modified File
    TEXT
  end

  def test_names_three_gems_and_counts_the_rest
    assert_equal '  via alpha, beta, gamma', drawn(app(5), *GEMS.first(3).map { |name| gem_line(name, 1) }, test_line(9))[1]
    assert_equal '  via alpha, beta, gamma and 2 more', drawn(app(5), *GEMS.map { |name| gem_line(name, 1) }, test_line(9))[1]
  end

  def test_names_the_folder_of_a_file_that_is_not_in_a_gem
    write("#{@root}/shared/tools.rb", [])

    assert_equal '  shared: tools.rb:1 in Tools#call', drawn("#{@root}/shared/tools.rb:1:in 'Tools#call'", test_line(9)).first
  end

  def test_shows_the_original_line_for_code_without_a_file
    line = "(eval at #{@root}/gems/alpha-1.0/lib/alpha.rb:13):2:in 'call'"

    assert_equal "  #{line}", drawn(line, app(5), test_line(9)).first
    assert_equal(['  app/order.rb:5', '  test/order_test.rb:9'], drawn(app(5), line, test_line(9)).map { |text| text[/\A.*?:\d+/] })
  end

  def test_leaves_out_what_called_the_tests_line
    assert_equal 1, drawn(test_line(9), gem_line('alpha', 1), runner, "#{@project}/test/order_test.rb:2:in 'run'").size
  end

  def test_shows_up_to_eight_lines_and_the_tests_line
    lines = drawn(*(1..8).map { |number| app(number) }, test_line(9))

    assert_equal 9, lines.size
    refute_includes lines.join, 'more of your lines'
  end

  def test_counts_the_lines_past_the_limit
    hidden = [gem_line('alpha', 1), app(9), gem_line('beta', 1), app(10), gem_line('gamma', 1)]
    lines = drawn(*(1..8).map { |number| app(number) }, *hidden, test_line(9))

    assert_equal '  app/order.rb:8 in Order#call ➜ `order(8)`', lines[7]
    assert_equal '  (2 more of your lines, run with --verbose for the rest)', lines[8]
    assert lines[9].start_with?('  test/order_test.rb:9 in')
    assert_equal 10, lines.size
  end

  def test_shows_a_line_that_is_listed_twice_in_a_row_once
    lines = drawn("#{@project}/app/order.rb:1:in 'Array#each'", *(1..8).map { |number| app(number) }, test_line(9), test_line(9))

    assert_equal '  app/order.rb:1 in Order#call ➜ `order(1)` ◂', lines.first
    assert_equal 9, lines.size
  end

  def test_labels_the_first_line_from_the_most_recently_modified_file
    modified('app/order.rb', 0)
    modified('test/order_test.rb', 100)

    assert_equal([true, false, false], drawn(app(5), app(6), test_line(9)).map { |line| line.include?('· Most Recently Modified File') })
  end

  def test_has_no_label_when_the_most_recently_modified_file_is_hidden
    write('app/fresh.rb', ['fresh'])
    modified('test/order_test.rb', 100)
    modified('app/fresh.rb', 0)
    lines = drawn(*(1..8).map { |number| app(number) }, "#{@project}/app/fresh.rb:1:in 'Fresh#call'", test_line(9))

    refute_includes lines.join, 'Most Recently Modified File'
  end

  def test_says_how_often_a_loop_repeats_after_its_last_line
    lines = drawn(' +->> 1700 cycles of 2 lines:', " | #{app(5)}", " | #{app(6)}", ' +-<<', app(5), test_line(9))

    assert_equal([nil, 'part of a 2-line loop that repeats 1,700 times', nil, nil], lines.map { |line| line[/\((part of .*)\)\z/, 1] })
  end

  def test_keeps_how_often_a_loop_repeats_when_its_last_line_is_listed_again
    lines = drawn(' +->> 1700 cycles of 2 lines:', " | #{app(5)}", " | #{app(6)}", ' +-<<', app(6), test_line(9))

    assert_equal([nil, 'part of a 2-line loop that repeats 1,700 times', nil], lines.map { |line| line[/\((part of .*)\)\z/, 1] })
  end

  def test_says_how_often_a_loop_repeats_when_some_of_its_lines_are_hidden
    nested = [' |  +->> 4 cycles of 1 lines:', " |  | #{app(3)}", ' |  +-<<']
    repeated = [" | #{app(1)}", " | #{app(2)}", *nested, *(4..10).map { |number| " | #{app(number)}" }]
    lines = drawn(' +->> 900 cycles of 13 lines:', *repeated, ' +-<<', test_line(9))

    assert lines[7].end_with?('`order(8)` (part of a 10-line loop that repeats 900 times)')
    assert_equal '  (2 more of your lines, run with --verbose for the rest)', lines[8]
    assert_equal 1, lines.join.scan('repeats').size
  end

  def test_says_how_often_a_loop_within_a_gem_repeats
    repeated = [' +->> 1700 cycles of 2 lines:', " | #{gem_line('alpha', 4)}", " | #{gem_line('alpha', 5)}", ' +-<<']
    note = '(part of a 2-line loop that repeats 1,700 times)'

    assert_equal "  via alpha #{note}", drawn(gem_line('beta', 3), *repeated, test_line(9))[1]
    assert_equal "  via alpha #{note}", drawn(gem_line('alpha', 3), *repeated, test_line(9))[1]
    assert_equal "  alpha: alpha.rb:4 in Alpha#call #{note}", drawn(*repeated, test_line(9)).first
    assert_equal 2, drawn(*repeated, test_line(9)).size
  end

  def test_says_which_gem_each_loop_is_in
    loops = [' +->> 1700 cycles of 1 lines:', " | #{gem_line('alpha', 4)}", ' +-<<', ' +->> 30 cycles of 1 lines:', " | #{gem_line('beta', 4)}", ' +-<<']

    assert_drawn(<<~TEXT, app(5), gem_line('gamma', 1), *loops, gem_line('delta', 1), test_line(9))
      app/order.rb:5 in Order#call ➜ `order(5)` ◂
      via gamma
      via alpha (repeats 1,700 times)
      via beta (repeats 30 times)
      via delta
      test/order_test.rb:9 in OrderTest#test_call ➜ `check(9)` · Most Recently Modified File
    TEXT
  end

  def test_names_the_gems_after_a_loop_that_raised_without_the_one_that_did
    repeated = [' +->> 1700 cycles of 1 lines:', " | #{gem_line('alpha', 4)}", ' +-<<']
    others = %w[alpha beta gamma delta].map { |name| gem_line(name, 1) }

    assert_equal ['  alpha: alpha.rb:4 in Alpha#call (repeats 1,700 times)', '  via beta, gamma, delta'], drawn(*repeated, *others, test_line(9)).first(2)
  end

  def test_does_not_say_a_gem_repeats_when_only_ruby_does
    repeated = [' +->> 1700 cycles of 1 lines:', " | <internal:kernel>:187:in 'Kernel#loop'", ' +-<<']

    assert_equal '  via alpha', drawn(app(5), gem_line('alpha', 1), *repeated, gem_line('alpha', 2), test_line(9))[1]
    assert_equal 3, drawn(app(5), gem_line('alpha', 1), *repeated, gem_line('alpha', 2), test_line(9)).size
  end

  def test_says_how_often_a_loop_repeats_on_a_project_line_rather_than_a_gem
    repeated = [' +->> 1700 cycles of 2 lines:', " | #{gem_line('alpha', 4)}", " | #{app(5)}", " | #{gem_line('beta', 4)}", ' +-<<']
    lines = drawn(gem_line('alpha', 3), *repeated, test_line(9))

    assert_equal(['alpha: alpha.rb:3 in Alpha#call', 'via beta'], lines.values_at(0, 2).map(&:strip))
    assert_equal([false, true, false, false], lines.map { |line| line.include?('repeats 1,700 times') })
  end

  def test_shows_the_original_line_when_the_file_is_gone_by_the_time_it_prints
    write('app/generated.rb', ['generated'])
    line = "#{@project}/app/generated.rb:1:in 'Generated#call'"
    output = output(line, test_line(9))
    output.backtrace.project_locations
    File.delete('app/generated.rb')

    assert_equal "  #{line} ◂", output.tokens.first.map(&:last).join
  end

  def test_lists_what_ran_when_no_line_is_from_the_project
    lines = drawn(*(1..25).map { |number| gem_line('alpha', number) }, runner, app(5))

    assert_equal((1..20).map { |number| "  #{@root}/gems/alpha-1.0/lib/alpha.rb:#{number}" }, lines)
  end

  def test_full_lists_every_line
    lines = drawn(gem_line('alpha', 3), *(1..9).map { |number| app(number) }, test_line(9), runner, test_line(2), full: true)

    assert_equal "  #{@root}/gems/alpha-1.0/lib/alpha.rb:3", lines.first
    assert_equal "  #{@project}/app/order.rb:9 in Order#call ➜ `order(9)`", lines[9]
    assert_equal "  #{@project}/test/order_test.rb:2 in OrderTest#test_call ➜ `check(2)`", lines.last
    assert_equal 13, lines.size
  end

  def test_full_uses_short_paths_when_every_line_is_from_the_project
    assert_equal '  app/order.rb:5 in Order#call ➜ `order(5)`', drawn(app(5), test_line(9), full: true).first
  end

  def test_draws_nothing_without_a_backtrace
    assert_empty drawn
    assert_empty drawn(full: true)
  end

  private

  def app(number) = "#{@project}/app/order.rb:#{number}:in 'Order#call'"

  def test_line(number) = "#{@project}/test/order_test.rb:#{number}:in 'OrderTest#test_call'"

  def gem_line(name, number) = "#{@root}/gems/#{name}-1.0/lib/#{name}.rb:#{number}:in '#{name.capitalize}#call'"

  def runner = "#{Minitest::Heat.minitest_test_path}:94:in 'Minitest::Test#run'"

  def write(path, lines)
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, lines.join("\n"))
  end

  def modified(path, seconds_ago) = File.utime(Time.now, Time.now - seconds_ago, path)

  def output(*raw_backtrace, full: false)
    locations = Minitest::Heat::Locations.new(["#{@project}/test/order_test.rb", 8], raw_backtrace)

    Minitest::Heat::Output::Backtrace.new(locations, full: full)
  end

  def drawn(*, **) = output(*, **).tokens.map { |line| line.map(&:last).join }

  # Every line is indented, so the expected text leaves that out
  def assert_drawn(text, *) = assert_equal(text.lines(chomp: true).map { |line| "  #{line}" }, drawn(*))
end
