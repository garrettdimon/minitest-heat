# frozen_string_literal: true

source 'https://rubygems.org'

# Runtime dependencies in minitest-heat.gemspec
gemspec

gem 'minitest', ENV.fetch('MINITEST_VERSION') if ENV['MINITEST_VERSION']

# Needed to run the tests
gem 'rake', '>= 13.0'
gem 'simplecov'
gem 'simplecov_json_formatter'

# CI's test jobs skip these because the tests don't need them and they're slow to install.
group :tools do
  gem 'bundler-audit', '>= 0.9'
  gem 'debug'
  gem 'flay'
  gem 'flog'
  gem 'reek'
  gem 'reviewer'
  gem 'rubocop'
  gem 'rubocop-minitest'
  gem 'rubocop-rake'
end
