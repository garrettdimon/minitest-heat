# frozen_string_literal: true

require_relative 'gem_names'

module Minitest
  module Heat
    class Backtrace
      # Picks what to show from a crash: the project's lines nearest to it and the test's own line,
      #   with the gems that ran between them as context. It's the lines as Ruby lists them if every
      #   line was asked for, or if there's nothing from the project to point to.
      class Excerpt
        # The most project lines to show, not counting the test's line
        LIMIT = 8

        # The most lines to list when none of them are from the project
        LISTED_LIMIT = 20

        # A line from the backtrace. Those from outside the project have the name of their gem, unless
        #   the lines are listed as Ruby lists them.
        Line = Struct.new(:location, :repetition, :project, :gem_name)

        # The names of the gems in a run of lines, and the loop if the run is one
        Gems = Struct.new(:names, :repetition)

        # @param backtrace [Backtrace] the crash's backtrace
        # @param full [Boolean] true for every line, even those from outside the test
        def initialize(backtrace, full: false)
          @backtrace = backtrace
          @full = full
        end

        # What to show, in the backtrace's order. Each row has a kind and a value:
        #   - `:raised` and the Line that raised, if it's outside the project
        #   - `:project` and a Line from the project
        #   - `:via` and the Gems that ran between two of those lines
        #   - `:hidden` and the number of the project's lines that were left out
        #   - `:listed` and a Line as Ruby lists it, in which case every row is
        #
        # @return [Array<Array(Symbol, Object)>]
        def rows
          return listed_rows(@backtrace.locations) if @full

          project_lines = lines.select(&:project)
          return listed_rows(@backtrace.inside_test.first(LISTED_LIMIT)) if project_lines.empty?

          test_line = project_lines.last
          hidden = project_lines.size - LIMIT - 1
          return rows_through(test_line) unless hidden.positive?

          [*rows_through(project_lines[LIMIT - 1]), [:hidden, hidden], [:project, test_line]]
        end

        private

        def listed_rows(locations)
          locations.map { |location| [:listed, Line.new(location, location.repetition, location.project_file?)] }
        end

        def rows_through(last_line)
          lines
            .take(lines.index(last_line) + 1)
            .chunk_while { |line, next_line| line.project == next_line.project && gem_loop(line).equal?(gem_loop(next_line)) }
            .flat_map { |group| group.first.project ? group.map { |line| [:project, line] } : gem_rows(group) }
        end

        def gem_rows(group)
          raised = group.first if group.first.equal?(lines.first)
          names = group.map(&:gem_name).uniq - [nil, GemNames::RUBY, raised&.gem_name]

          [([:raised, raised] if raised), ([:via, Gems.new(names, gem_loop(group.first))] if names.any?)].compact
        end

        # The loop a line is part of, if there's a gem to name and neither the line that raised nor one
        #   of the project's lines can say how often it repeats
        def gem_loop(line)
          @gem_loops ||= begin
            named = lines.reject { |other| [nil, GemNames::RUBY].include?(other.gem_name) }

            named.to_set(&:repetition) - [lines.first, *lines.select(&:project)].map(&:repetition)
          end
          line.repetition if @gem_loops.include?(line.repetition)
        end

        # Ruby can list a line of the project twice in a row, such as once for `Array#each` and once
        #   for the method that calls it. The second one names the project's method.
        def lines
          @lines ||= @backtrace.inside_test.chunk_while { |location, other| same_project_line?(location, other) }.map do |same|
            location = same.last

            Line.new(location, same.filter_map(&:repetition).last, project?(location), (gem_names.name(location) unless project?(location)))
          end
        end

        def same_project_line?(location, other)
          project?(location) && project?(other) && location.to_a == other.to_a
        end

        # Checking each location again would look for its file on disk every time
        def project?(location)
          @project_locations ||= Set.new.compare_by_identity.merge(@backtrace.project_locations)
          @project_locations.include?(location)
        end

        def gem_names = (@gem_names ||= GemNames.new)
      end
    end
  end
end
