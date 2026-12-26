# frozen_string_literal: true

module Minitest
  module Heat
    class Output
      # Builds the collection of tokens for displaying a backtrace when an exception occurs
      class Backtrace
        # How many gems to name on one line
        GEM_COUNT = 3

        INDENTATION = [:default, '  '].freeze
        NEAREST = [:error, ' ◂'].freeze

        attr_reader :locations, :backtrace

        # @param locations [Heat::Locations] the locations of the crash
        # @param full [Boolean] true to show every line, even those from outside the test
        def initialize(locations, full: false)
          @locations = locations
          @backtrace = locations.backtrace
          @full = full
        end

        # @return [Array<Array>] the tokens for each line of output
        def tokens
          rows = ::Minitest::Heat::Backtrace::Excerpt.new(backtrace, full: @full).rows
          _, nearest = rows.assoc(:project)
          prepare(rows)

          rows.map do |kind, value|
            row = [INDENTATION, *row_tokens(kind, value)]
            value.equal?(nearest) ? [*row, NEAREST] : row
          end
        end

        private

        # Works out what depends on more than one line:
        #   - If every line is from the project, repeating its folder each time is only noise.
        #   - The first line from the most recently modified file is noted, if there's another line
        #     from the project to compare it to.
        #   - How often a loop repeats follows the last of its lines that's shown, or the names of its
        #     gems if none are.
        def prepare(rows)
          values = rows.map(&:last)
          lines = values.grep(::Minitest::Heat::Backtrace::Excerpt::Line)
          gems = values.grep(::Minitest::Heat::Backtrace::Excerpt::Gems)
          project_lines = lines.select(&:project)

          @listed_path = project_lines.size == lines.size ? :relative_path : :absolute_path
          @fresh_line = freshest(project_lines) if project_lines.size > 1
          @loop_ends = [*gems, *lines].to_h { |shown| [shown.repetition, shown] }
        end

        def freshest(lines)
          pathname = locations.freshest&.pathname

          lines.find { |line| line.location.pathname == pathname }
        end

        def row_tokens(kind, value)
          case kind
          when :project then [*project_tokens(value.location, :relative_path), *note_tokens(value)]
          when :raised  then [[:muted, raised_line(value)], *note_tokens(value)]
          when :listed  then [*listed_tokens(value), *note_tokens(value)]
          when :via     then [[:muted, "via #{gem_list(value.names)}"], *note_tokens(value)]
          when :hidden  then [[:muted, "(#{value} more of your lines, run with --verbose for the rest)"]]
          end
        end

        def listed_tokens(line)
          line.project ? project_tokens(line.location, @listed_path) : [[:muted, outside_line(line.location)]]
        end

        def project_tokens(location, path_format)
          # A test can remove a file it created before the report prints
          return [[:muted, location.raw_text]] unless location.file_exists?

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
          return outside_line(location) unless line.gem_name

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
