# frozen_string_literal: true

require_relative 'heat_reporter'

# :reek:IrresponsibleModule - reopening Minitest module for plugin registration
module Minitest
  def self.plugin_heat_options(opts, options)
    opts.on '--heat-json', 'Output results as JSON instead of human-readable format' do
      options[:heat_json] = true
    end
  end

  def self.plugin_heat_init(options)
    return if reporter.reporters.any? { |existing| existing.is_a?(HeatReporter) }

    io = options.fetch(:io, $stdout)

    reporter.reporters.reject! do |reporter|
      # Minitest Heat acts as a unified Progress *and* Summary reporter. Using other reporters of
      # those types in conjunction with it creates some overly-verbose output
      reporter.is_a?(ProgressReporter) || reporter.is_a?(SummaryReporter) || rails_reporter?(reporter)
    end

    heat = HeatReporter.new(io, options)
    self.reporter.reporters << heat
    after_run { heat.report_unfinished_run }
  end

  # Rails swaps Minitest's progress reporter for its own, which also prints each failure
  def self.rails_reporter?(reporter)
    defined?(::Rails::TestUnitReporter) && reporter.is_a?(::Rails::TestUnitReporter)
  end
  private_class_method :rails_reporter?
end
