# frozen_string_literal: true

require 'test_helper'

class Minitest::HeatGemPackageTest < Minitest::Test
  ROOT = File.expand_path('../..', __dir__)
  DOCUMENTS = %w[CHANGELOG.md CODE_OF_CONDUCT.md LICENSE.txt README.md].freeze

  def test_packages_the_library_and_nothing_for_development
    library = Dir.glob('lib/**/*', base: ROOT).select { |path| File.file?(File.join(ROOT, path)) }
    specification = Gem::Specification.load(File.join(ROOT, 'minitest-heat.gemspec'))

    assert_equal [*library, *DOCUMENTS, 'minitest-heat.gemspec'].sort, specification.files.sort
  end
end
