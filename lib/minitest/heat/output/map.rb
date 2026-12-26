# frozen_string_literal: true

module Minitest
  module Heat
    class Output
      # Generates the tokens to output the resulting heat map
      class Map
        attr_accessor :results

        def initialize(results)
          @results = results
          @tokens = []
        end

        def tokens
          files = relevant_files
          most_files = Heat::Map::MAXIMUM_FILES_TO_SHOW

          files.take(most_files).each do |hit|
            # Add a new line
            @tokens << [[:muted, '']]

            # Build the summary line for the file
            @tokens << file_summary_tokens(hit)

            # Only display more details if the same line number shows up more than once
            @tokens += repeated_lines_tokens(hit)
          end

          @tokens += unlisted_files_tokens(files.size - most_files)
        end

        private

        # Focus on the relevant issues based on most significant problems. i.e. If there are
        # legitimate failures or errors, skips and slows aren't relevant. That has to happen before
        # the list is shortened, or files with only skips and slows take the place of failing ones.
        #
        # Files rank only by the issues shown for them, and equal ones by path. Otherwise, issues
        # that aren't shown, or the order the tests ran in, would decide which files get listed.
        def relevant_files
          types = relevant_issue_types
          files = results.heat_map.hits.values.select { |hit| relevant_issue_types?(hit) }

          files.sort_by { |hit| [-hit.weight(types), hit.pathname.to_s] }
        end

        def unlisted_files_tokens(count)
          return [] unless count.positive?

          files = count == 1 ? 'file' : 'files'
          problems = ' with problems' if results.problems?

          [[[:muted, '']], [[:muted, "(#{count} more #{files}#{problems})"]]]
        end

        def repeated_lines_tokens(hit)
          repeated_lines(hit).flat_map do |line_number, traces|
            # A short summary explaining the details that will follow
            summary = [[:default, "  Line #{line_number}"], [:muted, ' issues triggered from:']]

            # The last relevant location for each error's backtrace
            [summary, *origination_sources(traces)]
          end
        end

        def origination_sources(traces)
          shared_origins = traces.filter_map { |trace| trace.locations.last&.to_a }.tally

          traces
            .filter_map { |trace| origination_location(trace, shared_origins) }
            .sort_by(&:line_number)
            .map { |location| origination_location_token(location) }
        end

        # The earliest project line from the backtrace—this is probably wholly incorrect in terms
        # of what would be the most helpful line to display, but it's a start. When several tests
        # have the same one, such as a shared `setup`, only their definitions tell them apart.
        def origination_location(trace, shared_origins)
          location = trace.locations.last
          return location if location && shared_origins[location.to_a] == 1

          trace.test_definition || location
        end

        def file_summary_tokens(hit)
          pathname_tokens = pathname(hit)
          line_number_list_tokens = line_number_tokens_for_hit(hit)

          [*pathname_tokens, *line_number_list_tokens]
        end

        def origination_location_token(location)
          [
            [:muted, "  #{Output::SYMBOLS[:arrow]} "],
            [:default, location.relative_filename],
            [:muted, ':'],
            [:default, location.line_number],
            [:muted, " in #{location.container}"],
            [:muted, " #{Output::SYMBOLS[:arrow]} `#{location.source_code.line&.strip || '(source unavailable)'}`"]
          ]
        end

        def relevant_issue_types
          # These are always relevant.
          issue_types = %i[error broken failure]

          # These are only relevant if there aren't more serious isues.
          issue_types << :skipped unless results.problems?
          issue_types << :painful unless results.problems? || results.skips.any?
          issue_types << :slow    unless results.problems? || results.skips.any?

          issue_types
        end

        def relevant_issue_types?(hit)
          # The intersection of which issue types are relevant based on the context and which issues
          # matc those issue types
          intersection_issue_types = relevant_issue_types & hit.issues.keys

          intersection_issue_types.any?
        end

        # @return [Array<Array>] each line number with more than one issue, in order, with its traces
        def repeated_lines(hit)
          types = relevant_issue_types

          hit.lines
             .transform_values { |traces| traces.select { |trace| types.include?(trace.type) } }
             .select { |_, traces| traces.size > 1 }
             .sort_by { |line_number, _| Integer(line_number) }
        end

        def pathname(hit)
          directory = hit.pathname.dirname.to_s.delete_prefix("#{Heat.project_root}/")
          filename = hit.pathname.basename.to_s

          [
            [:default, "#{directory}/"],
            [:bold, filename],
            [:default, ' · ']
          ]
        end

        # Gets the list of line numbers for a given hit location (i.e. file) so they can be
        #   displayed after the file name to show which lines were problematic
        # @param hit [Hit] the instance to extract line numbers from
        #
        # @return [Array<Symbol,String>] [description]
        def line_number_tokens_for_hit(hit)
          line_number_tokens = []

          relevant_issue_types.each do |issue_type|
            # Retrieve any line numbers for the issue type
            line_numbers_for_issue_type = hit.issues.fetch(issue_type) { [] }

            # Build the list of tokens representing styled line numbers
            line_numbers_for_issue_type.uniq.sort.each do |line_number|
              frequency = line_numbers_for_issue_type.count(line_number)

              line_number_tokens += line_number_token(issue_type, line_number, frequency)
            end
          end

          line_number_tokens.compact
        end

        # Builds a token representing a styled line number
        #
        # @param style [Symbol] the relevant display style for the issue
        # @param line_number [Integer] the affected line number
        #
        # @return [Array<Symbol,Integer>] array token representing the line number and issue type
        def line_number_token(style, line_number, frequency)
          if frequency > 1
            [
              [style, line_number.to_s],
              [:muted, "✕#{frequency} "]
            ]
          else
            [[style, "#{line_number} "]]
          end
        end

        # # Sorts line number tokens so that line numbers are displayed in order regardless of their
        # #   underlying issue type
        # #
        # # @param hit [Hit] the instance of the hit file details to build the heat map entry
        # #
        # # @return [Array] the arrays representing the line number tokens to display next to a file
        # #   name in the heat map. ex [[:error, 12], [:falure, 13]]
        # def sorted_line_number_list(hit)
        #   # Sort the collected group of line number hits so they're in order
        #   line_number_tokens_for_hit(hit).sort do |a, b|
        #     # Ensure the line numbers are integers for sorting (otherwise '100' comes before '12')
        #     first_line_number = Integer(a[1].strip)
        #     second_line_number = Integer(b[1].strip)

        #     first_line_number <=> second_line_number
        #   end
        # end
      end
    end
  end
end
