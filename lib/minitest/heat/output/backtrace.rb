# frozen_string_literal: true

module Minitest
  module Heat
    class Output
      # Builds the collection of tokens for displaying a backtrace when an exception occurs
      class Backtrace
        # How many lines to show when none of them are from the project
        LINE_COUNT = 20

        # How many gems to name on one line
        GEM_COUNT = 3

        INDENTATION = [:default, '  '].freeze
        NEAREST = [:error, '▸ '].freeze

        attr_reader :locations, :backtrace

        # @param locations [Heat::Locations] the locations of the crash
        # @param full [Boolean] true to show every line, even those from outside the test
        def initialize(locations, full: false)
          @locations = locations
          @backtrace = locations.backtrace
          @full = full
        end

        # The project's lines, with the gems between them as context. It's the lines as Ruby lists
        #   them if every line was asked for, or if there's nothing from the project to point to.
        #
        # @return [Array<Array>] the tokens for each line of output
        def tokens
          rows = @full ? [] : ::Minitest::Heat::Backtrace::Highlights.new(backtrace).rows

          rows.empty? ? listed_tokens : highlighted_tokens(rows)
        end

        private

        def listed_tokens
          shown = @full ? backtrace.locations : backtrace.inside_test.first(LINE_COUNT)
          lines = shown.map do |location|
            ::Minitest::Heat::Backtrace::Highlights::Line.new(location, location.repetition, location.project_file?)
          end
          # If every line is from the project, repeating its folder each time is only noise
          path_format = lines.all?(&:project) ? :relative_path : :absolute_path
          find_noted_lines(lines)

          lines.map do |line|
            text = line.project ? project_tokens(line.location, path_format) : [[:muted, outside_line(line.location)]]
            [INDENTATION, *text, *note_tokens(line)]
          end
        end

        def highlighted_tokens(rows)
          lines = rows.filter_map { |kind, value| value if %i[raised project].include?(kind) }
          nearest = lines.find(&:project)
          find_noted_lines(lines)

          rows.map do |kind, value|
            [value.equal?(nearest) ? NEAREST : INDENTATION, *row_tokens(kind, value)]
          end
        end

        def row_tokens(kind, value)
          case kind
          when :project then [*project_tokens(value.location, :relative_path), *note_tokens(value)]
          when :raised  then [[:muted, raised_line(value)], *note_tokens(value)]
          when :via     then [[:muted, "via #{gem_list(value)}"]]
          when :hidden  then [[:muted, "(#{value} more of your lines, run with --verbose for the rest)"]]
          end
        end

        def project_tokens(location, path_format)
          source_line = location.source_code.line

          [
            [:default, location.public_send(path_format)],
            [:bold, location.filename],
            [:muted, ':'],
            [:bold, location.line_number],
            [:muted, "#{container(location)} #{Output::SYMBOLS[:arrow]} `#{source_line&.strip || '(source unavailable)'}`"]
          ]
        end

        # Describes a line from a gem, from Ruby itself, or without a file on disk, such as an `eval`
        def outside_line(location)
          return ruby_line(location) if location.internal?
          return location.raw_text unless location.file_exists?

          "#{location.absolute_filename}:#{location.line_number}"
        end

        def raised_line(line)
          location = line.location
          return outside_line(location) if line.gem_name.nil? || location.internal?

          "#{line.gem_name}: #{location.filename}:#{location.line_number}#{container(location)}"
        end

        def ruby_line(location)
          name = location.raw_pathname.delete_prefix(Location::INTERNAL_PREFIX).delete_suffix('>')

          "ruby: #{name}:#{location.line_number}#{container(location)}"
        end

        def container(location)
          " in #{location.raw_container}" unless location.raw_container.to_s.empty?
        end

        def gem_list(names)
          more = names.size - GEM_COUNT

          "#{names.first(GEM_COUNT).join(', ')}#{" and #{more} more" if more.positive?}"
        end

        # Finds the lines to add a note to: the first one from the most recently modified file, if
        #   there's another line to compare it to, and the last one that's shown from each loop
        def find_noted_lines(lines)
          project_lines = lines.select(&:project)
          @fresh_line = project_lines.find { |line| line.location.pathname == locations.freshest&.pathname } if project_lines.size > 1
          @loop_ends = lines.to_h { |line| [line.repetition, line] }
        end

        def note_tokens(line)
          notes = []
          notes << [:muted, " (#{line.repetition})"] if line.repetition && line.equal?(@loop_ends[line.repetition])
          notes << [:default, " #{Output::SYMBOLS[:middot]} Most Recently Modified File"] if line.equal?(@fresh_line)
          notes
        end
      end
    end
  end
end
