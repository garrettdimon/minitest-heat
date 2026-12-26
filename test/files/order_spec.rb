# frozen_string_literal: true

require_relative '../support/heat_activation'
require 'minitest/spec'
require_relative 'exit_status_source'

# Run only in a subprocess.
describe 'Order' do
  it 'fails' do
    total = 1

    _(total).must_equal 2
  end

  it 'crashes' do
    total = nil

    total.fetch(:amount)
  end

  it 'crashes in the code it calls' do
    ExitStatusSource.raise_error
  end

  describe 'when nested' do
    it 'crashes' do
      raise 'broke in the nested spec'
    end
  end
end
