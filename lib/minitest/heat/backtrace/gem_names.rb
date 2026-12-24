# frozen_string_literal: true

require 'rbconfig'

module Minitest
  module Heat
    class Backtrace
      # Names the gem that a line outside the project belongs to
      class GemNames
        RUBY = 'ruby'

        def initialize
          # RubyGems can be off or only partly loaded, and another thread can load a gem in the meantime
          loaded = defined?(Gem.loaded_specs) ? Gem.loaded_specs.dup : {}
          @names = loaded.to_h { |name, spec| [Heat.utf8(spec.full_gem_path), name] }
          @names[Heat.utf8(RbConfig::CONFIG['rubylibdir'])] = RUBY
        end

        # @param location [Location] a line outside the project
        #
        # @return [String, nil] the gem's name, `ruby` for Ruby's standard library, the name of the
        #   file's folder if it isn't in a gem, or nil if there's no file
        def name(location)
          return unless location.file_exists?

          pathname = location.pathname
          folder = pathname.ascend.find { |path| @names.key?(path.to_s) }

          folder ? @names[folder.to_s] : pathname.dirname.basename.to_s
        end
      end
    end
  end
end
