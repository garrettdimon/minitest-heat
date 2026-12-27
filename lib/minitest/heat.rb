# frozen_string_literal: true

require_relative 'heat/configuration'
require_relative 'heat/backtrace'
require_relative 'heat/hit'
require_relative 'heat/issue'
require_relative 'heat/location'
require_relative 'heat/locations'
require_relative 'heat/map'
require_relative 'heat/output'
require_relative 'heat/results'
require_relative 'heat/source'
require_relative 'heat/test_threads'
require_relative 'heat/timer'
require_relative 'heat/version'

module Minitest
  # Custom Minitest reporter focused on generating output designed around efficiently identifying
  # issues and potential solutions
  # - Colorize the Output
  # - What files had the most errors?
  # - Show the most impacted areas first.
  # - Show lowest-level (most nested code) frist.
  #
  # Pulls from existing reporters:
  #   https://github.com/seattlerb/minitest/blob/master/lib/minitest.rb#L554
  #
  # Lots of insight from:
  #   http://www.monkeyandcrow.com/blog/reading_ruby_minitest_plugin_system/
  #
  # And a good example available at:
  #   https://github.com/adamsanderson/minitest-snail
  #
  # Pulls from minitest-color as well:
  #   https://github.com/teoljungberg/minitest-color/blob/master/lib/minitest/color_plugin.rb
  module Heat
    class << self
      attr_writer :configuration, :project_root
    end

    def self.configuration
      @configuration ||= Configuration.new
    end

    def self.reset
      @configuration = Configuration.new
    end

    def self.configure
      yield(configuration)
    end

    # Ruby labels text from outside Ruby source (paths, file contents, command output) with the
    # locale's encoding, which is US-ASCII or binary under `LC_ALL=C` or an unrecognized locale.
    # That text is overwhelmingly UTF-8, so unlabeled bytes are read as UTF-8 and text in any other
    # encoding is converted. Anything that isn't valid UTF-8 is replaced so that comparing,
    # displaying or serializing the text can't raise.
    #
    # @param text [String, nil] text from outside Ruby source
    #
    # @return [String, nil] valid UTF-8 text
    def self.utf8(text)
      return text unless text.is_a?(String)

      case text.encoding
      when Encoding::UTF_8, Encoding::US_ASCII, Encoding::BINARY
        String.new(text, encoding: Encoding::UTF_8).scrub
      else
        text.encode(Encoding::UTF_8, invalid: :replace, undef: :replace)
      end
    end

    # The directory the tests run from, which identifies project files. It's remembered for the whole
    # run because a test can change folders or delete the one it's in.
    #
    # @return [String] the remembered folder, or the current one outside a run, as UTF-8
    def self.project_root = @project_root || utf8(Dir.pwd)

    # Remembers the current directory as the project's, unless one is remembered already
    #
    # @return [String, nil] the directory if this call remembered it, so the caller is the one to clear it
    def self.remember_project_root
      return if @project_root

      @project_root = utf8(starting_directory)
    end

    # When a test file deleted the current directory while loading, `PWD` usually still has the one
    # the shell started Ruby in
    def self.starting_directory
      Dir.pwd
    rescue SystemCallError
      ENV.fetch('PWD', '/')
    end
    private_class_method :starting_directory

    # The file Minitest calls every test from. It's found through a constant because a project can
    # replace the methods defined there, but not where the constant was first defined.
    #
    # @return [String] the path to the `minitest/test.rb` that's loaded
    def self.minitest_test_path
      @minitest_test_path ||= utf8(File.expand_path(Minitest::Test.const_source_location(:LifecycleHooks).first))
    end
  end
end
