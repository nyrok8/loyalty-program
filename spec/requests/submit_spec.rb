# frozen_string_literal: true

require_relative '../spec_helper'

RSpec.describe 'POST /submit' do
  def create_operation(user_id: 1)
    body = JSON.parse(File.read(File.expand_path('../fixtures/operation.json', __dir__)))
    post '/operation', body.merge('user_id' => user_id).to_json, 'CONTENT_TYPE' => 'application/json'
    JSON.parse(last_response.body).fetch('operation_id')
  end

  def submit(operation_id:, write_off:)
    body = JSON.parse(File.read(File.expand_path('../fixtures/submit.json', __dir__)))
    post '/submit', body.merge('operation_id' => operation_id, 'write_off' => write_off).to_json,
         'CONTENT_TYPE' => 'application/json'
    JSON.parse(last_response.body)
  end

  it 'recalculates the total and the accrual for a partial write-off' do
    operation_id = create_operation

    body = submit(operation_id: operation_id, write_off: 150)

    expect(last_response.status).to eq(200)
    expect(body['status']).to eq('success')
    expect(body['message']).to be_a(String)
    expect(body['operation']).to eq(
      'user_id' => 1,
      'cashback' => 20.74,
      'cashback_percent' => 7.3,
      'discount' => 6.0,
      'discount_percent' => 0.81,
      'write_off' => 150.0,
      'summ' => 584.0
    )
  end

  it 'updates the operation and the user balance' do
    operation_id = create_operation

    submit(operation_id: operation_id, write_off: 150)

    operation = Operation[operation_id]
    expect(operation.done).to be_truthy
    expect(operation.write_off.to_f).to eq(150.0)
    expect(operation.cashback.to_f).to eq(20.74)
    expect(User[1].bonus.to_f).to eq(9870.74)
  end

  it 'keeps the accrual unchanged for a zero write-off' do
    operation_id = create_operation

    body = submit(operation_id: operation_id, write_off: 0)

    expect(body['operation']).to include('cashback' => 31.7, 'write_off' => 0.0, 'summ' => 734.0)
    expect(User[1].bonus.to_f).to eq(10_031.7)
  end

  it 'adds no cashback when 100% of the allowed amount is written off' do
    operation_id = create_operation

    body = submit(operation_id: operation_id, write_off: 434)

    expect(body['operation']).to include('cashback' => 0.0, 'summ' => 300.0)
    expect(User[1].bonus.to_f).to eq(9566.0)
  end

  it 'allows writing off the whole balance when it is below the allowed amount' do
    operation_id = create_operation
    User[1].update(bonus: 100)

    body = submit(operation_id: operation_id, write_off: 100)

    expect(last_response.status).to eq(200)
    expect(body['operation']).to include('write_off' => 100.0, 'summ' => 634.0, 'cashback' => 24.4)
    expect(User[1].bonus.to_f).to eq(24.4)
  end

  it 'confirms an operation for a noloyalty-only check' do
    post '/operation', { user_id: 1, positions: [{ id: 4, price: 150, quantity: 2 }] }.to_json,
         'CONTENT_TYPE' => 'application/json'
    operation_id = JSON.parse(last_response.body).fetch('operation_id')

    body = submit(operation_id: operation_id, write_off: 0)

    expect(body['operation']).to include('cashback' => 0.0, 'summ' => 300.0)
    expect(User[1].bonus.to_f).to eq(10_000.0)
  end

  it 'treats a missing write_off as a write-off of 0' do
    operation_id = create_operation
    body = JSON.parse(File.read(File.expand_path('../fixtures/submit.json', __dir__)))
    body.delete('write_off')

    post '/submit', body.merge('operation_id' => operation_id).to_json, 'CONTENT_TYPE' => 'application/json'

    expect(JSON.parse(last_response.body)['operation']).to include('write_off' => 0.0, 'cashback' => 31.7)
  end

  describe 'errors' do
    it '400 when the write-off exceeds the allowed amount, balance and operation stay unchanged' do
      operation_id = create_operation

      body = submit(operation_id: operation_id, write_off: 1000)

      expect(last_response.status).to eq(400)
      expect(body['status']).to eq('error')
      expect(Operation[operation_id].done).to be_falsey
      expect(User[1].bonus.to_f).to eq(10_000.0)
    end

    it '400 when the write-off exceeds the user balance' do
      operation_id = create_operation
      User[1].update(bonus: 100)

      body = submit(operation_id: operation_id, write_off: 200)

      expect(last_response.status).to eq(400)
      expect(body['status']).to eq('error')
    end

    it '400 for a negative write-off' do
      operation_id = create_operation

      body = submit(operation_id: operation_id, write_off: -10)

      expect(last_response.status).to eq(400)
      expect(body['status']).to eq('error')
    end

    it '400 for a non-numeric write_off' do
      operation_id = create_operation

      body = submit(operation_id: operation_id, write_off: 'abc')

      expect(last_response.status).to eq(400)
      expect(body['status']).to eq('error')
    end

    it '404 for a missing operation' do
      body = submit(operation_id: 999_999, write_off: 0)

      expect(last_response.status).to eq(404)
      expect(body).to eq('status' => 'error', 'message' => 'Operation not found')
    end

    it '404 for a non-scalar operation_id' do
      submit(operation_id: [1], write_off: 0)

      expect(last_response.status).to eq(404)
    end

    it '400 for a repeated confirmation' do
      operation_id = create_operation
      submit(operation_id: operation_id, write_off: 0)

      body = submit(operation_id: operation_id, write_off: 0)

      expect(last_response.status).to eq(400)
      expect(body['message']).to eq('Operation already confirmed')
    end
  end
end
