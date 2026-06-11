# frozen_string_literal: true

require 'bigdecimal'
require 'bigdecimal/util'
require_relative '../lib/api_error'

class Position
  def initialize(raw, product, template)
    @raw = raw
    @product = product
    @template = template
    @price = parse_number(raw['price'])
    @quantity = parse_number(raw['quantity'])
  end

  def summ = @price * @quantity

  def noloyalty? = type == 'noloyalty'

  def discount_percent
    return 0.to_d if noloyalty?

    @template.discount.to_d + (type == 'discount' ? modifier_value : 0)
  end

  def discount_summ = (summ * discount_percent / 100).round(2)

  def discounted_summ = summ - discount_summ

  def cashback_percent
    return 0.to_d if noloyalty?

    @template.cashback.to_d + (type == 'increased_cashback' ? modifier_value : 0)
  end

  def cashback_summ = (discounted_summ * cashback_percent / 100).round(2)

  def to_h
    {
      id: @raw['id'],
      price: @price.to_f,
      quantity: @quantity.to_f,
      type: type,
      value: type && !noloyalty? ? modifier_value.to_i : nil,
      description: description,
      discount_percent: discount_percent.to_f,
      discount_summ: discount_summ.to_f
    }
  end

  private

  def type = @product&.type

  def modifier_value = @product.value.to_d

  def description
    case type
    when 'discount' then "Additional discount #{modifier_value.to_i}%"
    when 'increased_cashback' then "Additional cashback #{modifier_value.to_i}%"
    when 'noloyalty' then 'Not included in the loyalty program'
    else 'Standard loyalty program rules'
    end
  end

  def parse_number(value)
    number = Float(value)
    raise ApiError, 'Invalid position' unless number.finite? && number.positive?

    number.to_d
  rescue TypeError, ArgumentError
    raise ApiError, 'Invalid position'
  end
end
