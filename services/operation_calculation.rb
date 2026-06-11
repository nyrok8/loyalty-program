# frozen_string_literal: true

require_relative '../models/user'
require_relative '../models/product'
require_relative '../models/operation'
require_relative '../models/position'
require_relative '../lib/api_error'

class OperationCalculation
  def initialize(params)
    @params = params
  end

  def call
    operation = persist_operation
    serialize(operation)
  end

  private

  def persist_operation
    Operation.create(
      user_id: user.id,
      check_summ: check_summ,
      discount: discount_summ,
      discount_percent: discount_percent,
      cashback: cashback_summ,
      cashback_percent: cashback_percent,
      allowed_write_off: loyal_summ,
      done: false
    )
  end

  def serialize(operation)
    {
      status: 'success',
      user: { id: user.id, name: user.name, loyalty: user.template.name },
      operation_id: operation.id,
      summ: check_summ.to_f,
      bonuses: bonuses,
      discounts: { summ: discount_summ.to_f, percent: discount_percent.to_f },
      positions: positions.map(&:to_h)
    }
  end

  def bonuses
    {
      balance: bonus.to_f,
      allowed_write_off: [bonus, loyal_summ].min.to_f,
      cashback_percent: cashback_percent.to_f,
      will_add: cashback_summ.to_f
    }
  end

  def user
    @user ||= begin
      id = @params['user_id']
      (id.is_a?(Integer) && User[id]) || raise(ApiError.new('User not found', 404))
    end
  end

  def positions
    @positions ||= begin
      raw = validated_positions
      products = Product.where(id: raw.map { |position| position['id'] }).as_hash(:id)
      raw.map { |position| Position.new(position, products[position['id']], user.template) }
    end
  end

  def validated_positions
    raw = @params['positions']
    raise ApiError, 'Positions are missing' unless raw.is_a?(Array) && raw.any? && raw.all?(Hash)
    raise ApiError, 'Invalid position' unless raw.all? { |position| position['id'].is_a?(Integer) }

    raw
  end

  def bonus = user.bonus

  def total_summ = positions.sum(&:summ)

  def discount_summ = positions.sum(&:discount_summ)

  def check_summ = total_summ - discount_summ

  def loyal_positions = positions.reject(&:noloyalty?)

  def loyal_summ = loyal_positions.sum(&:discounted_summ)

  def cashback_summ = loyal_positions.sum(&:cashback_summ)

  def discount_percent = (discount_summ / total_summ * 100).round(2)

  def cashback_percent
    loyal_summ.positive? ? (cashback_summ / loyal_summ * 100).round(2) : 0.to_d
  end
end
