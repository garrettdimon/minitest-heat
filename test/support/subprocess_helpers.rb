# frozen_string_literal: true

require 'open3'
require 'rbconfig'

# Runs a script in a child process, for behavior that only shows in a whole run.
module SubprocessHelpers
  ROOT = File.expand_path('../..', __dir__)

  # Settings that would change how the child runs
  CLEARED = %w[MT_NO_PLUGINS RAILS_ENV RAILS_MINITEST_PLUGIN SEED TESTOPTS].to_h { |name| [name, nil] }.freeze

  # @return [Array(String, String, Process::Status)] standard output, standard error and status
  def run_child(*, env: {}, chdir: ROOT)
    Open3.capture3(CLEARED.merge(env), RbConfig.ruby, "-I#{ROOT}/lib", *, chdir: chdir)
  end
end
