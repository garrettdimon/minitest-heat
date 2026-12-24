# frozen_string_literal: true

# Stands in for a project's own helpers, so its name doesn't look like a test's.
module AroundTests
  # Wraps every test, which puts this file at the outer end of every backtrace.
  def run
    @wrapped = true
    super
  end

  def with_order
    yield :order
  end
end
