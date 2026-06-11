# frozen_string_literal: true

require_relative '../spec_helper'

RSpec.describe Position do
  def build(raw = {}, product: nil, discount: 5, cashback: 10)
    template = Struct.new(:discount, :cashback).new(discount, cashback)
    described_class.new({ 'id' => 1, 'price' => 100, 'quantity' => 3 }.merge(raw), product, template)
  end

  def modifier(type, value) = Struct.new(:type, :value).new(type, value)

  context 'without a product modifier' do
    it 'applies the template percentages only' do
      position = build

      expect(position.summ.to_f).to eq(300.0)
      expect(position.discount_percent.to_f).to eq(5.0)
      expect(position.discount_summ.to_f).to eq(15.0)
      expect(position.discounted_summ.to_f).to eq(285.0)
      expect(position.cashback_percent.to_f).to eq(10.0)
      expect(position.cashback_summ.to_f).to eq(28.5)
    end

    it 'serializes with the standard description' do
      expect(build.to_h).to eq(
        id: 1, price: 100.0, quantity: 3.0,
        type: nil, value: nil,
        description: 'Standard loyalty program rules',
        discount_percent: 5.0, discount_summ: 15.0
      )
    end
  end

  context 'with a discount modifier' do
    it 'adds the extra percent to the template discount' do
      position = build(product: modifier('discount', 15))

      expect(position.discount_percent.to_f).to eq(20.0)
      expect(position.discount_summ.to_f).to eq(60.0)
      expect(position.cashback_percent.to_f).to eq(10.0)
      expect(position.cashback_summ.to_f).to eq(24.0)
      expect(position.to_h).to include(type: 'discount', value: 15, description: 'Additional discount 15%')
    end
  end

  context 'with an increased_cashback modifier' do
    it 'adds the extra percent to the template cashback' do
      position = build(product: modifier('increased_cashback', 10))

      expect(position.discount_percent.to_f).to eq(5.0)
      expect(position.cashback_percent.to_f).to eq(20.0)
      expect(position.cashback_summ.to_f).to eq(57.0)
      expect(position.to_h).to include(type: 'increased_cashback', value: 10,
                                       description: 'Additional cashback 10%')
    end
  end

  context 'with a noloyalty modifier' do
    it 'excludes the position from discounts and cashback' do
      position = build(product: modifier('noloyalty', 1))

      expect(position).to be_noloyalty
      expect(position.discount_percent.to_f).to eq(0.0)
      expect(position.discount_summ.to_f).to eq(0.0)
      expect(position.discounted_summ.to_f).to eq(300.0)
      expect(position.cashback_summ.to_f).to eq(0.0)
      expect(position.to_h).to include(type: 'noloyalty', value: nil,
                                       description: 'Not included in the loyalty program')
    end
  end

  it 'rounds money to 2 decimal places per position' do
    position = build({ 'price' => 33.33, 'quantity' => 1 })

    expect(position.discount_summ.to_f).to eq(1.67)
    expect(position.cashback_summ.to_f).to eq(3.17)
  end

  it 'accepts numeric strings for price and quantity' do
    expect(build({ 'price' => '99.9', 'quantity' => '2' }).summ.to_f).to eq(199.8)
  end

  context 'with an invalid price or quantity' do
    it 'rejects non-numeric, non-positive and missing values' do
      [{ 'price' => 'abc' }, { 'price' => 0 }, { 'price' => -5 },
       { 'quantity' => 0 }, { 'quantity' => nil }].each do |raw|
        expect { build(raw) }.to raise_error(ApiError, 'Invalid position')
      end
    end
  end
end
