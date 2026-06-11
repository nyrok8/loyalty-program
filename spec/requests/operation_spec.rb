# frozen_string_literal: true

require_relative '../spec_helper'

RSpec.describe 'POST /operation' do
  let(:request_body) { File.read(File.expand_path('../fixtures/operation.json', __dir__)) }

  def calculate(body)
    post '/operation', body, 'CONTENT_TYPE' => 'application/json'
    JSON.parse(last_response.body)
  end

  def calculate_for(user_id)
    calculate(JSON.parse(request_body).merge('user_id' => user_id).to_json)
  end

  context 'when the user is Bronze (cashback only)' do
    it 'calculates totals, discounts and bonuses' do
      body = calculate(request_body)

      expect(last_response.status).to eq(200)
      expect(body['status']).to eq('success')
      expect(body['user']).to eq('id' => 1, 'name' => 'Иван', 'loyalty' => 'Bronze')
      expect(body['operation_id']).to be_a(Integer)
      expect(body['summ']).to eq(734.0)
      expect(body['bonuses']).to eq(
        'balance' => 10_000.0,
        'allowed_write_off' => 434.0,
        'cashback_percent' => 7.3,
        'will_add' => 31.7
      )
      expect(body['discounts']).to eq('summ' => 6.0, 'percent' => 0.81)
    end

    it 'details every position' do
      positions = calculate(request_body).fetch('positions')

      expect(positions[0]).to eq(
        'id' => 1, 'price' => 100.0, 'quantity' => 3.0,
        'type' => nil, 'value' => nil,
        'description' => 'Standard loyalty program rules',
        'discount_percent' => 0.0, 'discount_summ' => 0.0
      )
      expect(positions[1]).to include(
        'type' => 'increased_cashback', 'value' => 10,
        'discount_percent' => 0.0, 'discount_summ' => 0.0
      )
      expect(positions[2]).to include(
        'type' => 'discount', 'value' => 15,
        'discount_percent' => 15.0, 'discount_summ' => 6.0
      )
      expect(positions[3]).to include(
        'type' => 'noloyalty',
        'discount_percent' => 0.0, 'discount_summ' => 0.0
      )
    end

    it 'persists the operation' do
      body = nil
      expect { body = calculate(request_body) }.to change { Operation.count }.by(1)

      operation = Operation[body.fetch('operation_id')]
      expect(operation.user_id).to eq(1)
      expect(operation.check_summ.to_f).to eq(734.0)
      expect(operation.discount.to_f).to eq(6.0)
      expect(operation.discount_percent.to_f).to eq(0.81)
      expect(operation.cashback.to_f).to eq(31.7)
      expect(operation.cashback_percent.to_f).to eq(7.3)
      expect(operation.allowed_write_off.to_f).to eq(434.0)
      expect(operation.done).to be_falsey
    end
  end

  context 'when the user is Silver (discount and cashback)' do
    it 'applies the template discount together with product modifiers' do
      body = calculate_for(2)

      expect(body['summ']).to eq(712.0)
      expect(body['discounts']).to eq('summ' => 28.0, 'percent' => 3.78)
      expect(body['bonuses']).to include(
        'allowed_write_off' => 412.0,
        'will_add' => 30.1,
        'cashback_percent' => 7.31
      )
    end
  end

  context 'when the user is Gold (discount only)' do
    it 'adds cashback only via the increased_cashback modifier' do
      body = calculate_for(3)

      expect(body['summ']).to eq(668.0)
      expect(body['discounts']).to eq('summ' => 72.0, 'percent' => 9.73)
      expect(body['bonuses']).to include(
        'allowed_write_off' => 368.0,
        'will_add' => 8.5,
        'cashback_percent' => 2.31
      )
    end
  end

  it 'caps the allowed write-off by the user bonus balance' do
    User[1].update(bonus: 100)

    body = calculate(request_body)

    expect(body['bonuses']).to include('balance' => 100.0, 'allowed_write_off' => 100.0)
  end

  it 'calculates a noloyalty-only check without discounts and bonuses' do
    body = calculate({ user_id: 1, positions: [{ id: 4, price: 150, quantity: 2 }] }.to_json)

    expect(body['summ']).to eq(300.0)
    expect(body['discounts']).to eq('summ' => 0.0, 'percent' => 0.0)
    expect(body['bonuses']).to include(
      'allowed_write_off' => 0.0,
      'will_add' => 0.0,
      'cashback_percent' => 0.0
    )
  end

  describe 'errors' do
    it '404 for an unknown user' do
      body = calculate({ user_id: 999, positions: [{ id: 1, price: 10, quantity: 1 }] }.to_json)

      expect(last_response.status).to eq(404)
      expect(body).to eq('status' => 'error', 'message' => 'User not found')
    end

    it '400 without positions' do
      body = calculate({ user_id: 1, positions: [] }.to_json)

      expect(last_response.status).to eq(400)
      expect(body['status']).to eq('error')
    end

    it '400 for a non-numeric price and does not persist an operation' do
      body = nil
      expect do
        body = calculate({ user_id: 1, positions: [{ id: 1, price: 'abc', quantity: 1 }] }.to_json)
      end.not_to(change { Operation.count })

      expect(last_response.status).to eq(400)
      expect(body['status']).to eq('error')
    end

    it '400 for zero or negative price or quantity' do
      [{ price: 0, quantity: 1 }, { price: -5, quantity: 1 }, { price: 10, quantity: 0 }].each do |position|
        calculate({ user_id: 1, positions: [position.merge(id: 1)] }.to_json)

        expect(last_response.status).to eq(400)
      end
    end

    it '400 for an infinite price and does not persist an operation' do
      expect do
        calculate(%({"user_id":1,"positions":[{"id":1,"price":1e400,"quantity":1}]}))
      end.not_to(change { Operation.count })

      expect(last_response.status).to eq(400)
    end

    it '404 for a non-scalar user_id' do
      calculate({ user_id: [1], positions: [{ id: 1, price: 10, quantity: 1 }] }.to_json)

      expect(last_response.status).to eq(404)
    end

    it '400 for a non-scalar position id' do
      calculate({ user_id: 1, positions: [{ id: [1], price: 10, quantity: 1 }] }.to_json)

      expect(last_response.status).to eq(400)
    end

    it '400 for malformed JSON' do
      body = calculate('{not json')

      expect(last_response.status).to eq(400)
      expect(body['status']).to eq('error')
    end
  end
end
