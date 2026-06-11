# frozen_string_literal: true

require 'bigdecimal'
require 'bigdecimal/util'
require_relative '../models/operation'
require_relative '../lib/api_error'

class OperationConfirmation
  def initialize(params)
    @params = params
  end

  def call
    validate!
    confirm!
    serialize
  end

  private

  def validate!
    raise ApiError, 'Write-off cannot be negative' if write_off.negative?
    raise ApiError, 'Write-off exceeds the allowed amount' if write_off > limit
  end

  def confirm!
    DB.transaction do
      updated = Operation.where(id: operation.id, done: false)
                         .update(write_off: write_off, cashback: new_cashback, done: true)
      raise ApiError, 'Operation already confirmed' if updated.zero?

      user.this.update(bonus: Sequel[:bonus] - write_off + new_cashback)
    end
  end

  def serialize
    { status: 'success', message: confirmation_message, operation: operation_summary }
  end

  def operation_summary
    {
      user_id: user.id,
      cashback: new_cashback.to_f,
      cashback_percent: operation.cashback_percent.to_f,
      discount: operation.discount.to_f,
      discount_percent: operation.discount_percent.to_f,
      write_off: write_off.to_f,
      summ: (operation.check_summ - write_off).to_f
    }
  end

  def confirmation_message
    "Operation confirmed. Bonuses written off: #{write_off.to_f}. Cashback added: #{new_cashback.to_f}."
  end

  def limit = [operation.allowed_write_off, user.bonus].min

  def operation
    @operation ||= begin
      id = @params['operation_id']
      operation = id.is_a?(Integer) && Operation[id]
      raise ApiError.new('Operation not found', 404) unless operation
      raise ApiError, 'Operation already confirmed' if operation.done

      operation
    end
  end

  def user = (@user ||= operation.user)

  def write_off
    @write_off ||= begin
      number = Float(@params['write_off'] || 0)
      raise ApiError, 'Invalid write_off value' unless number.finite?

      number.to_d
    rescue TypeError, ArgumentError
      raise ApiError, 'Invalid write_off value'
    end
  end

  def new_cashback
    return 0.to_d unless operation.allowed_write_off.positive?

    remaining = operation.allowed_write_off - write_off
    (operation.cashback * remaining / operation.allowed_write_off).round(2)
  end
end
