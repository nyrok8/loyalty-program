# frozen_string_literal: true

require 'sinatra/base'
require 'json'
require_relative 'lib/api_error'
require_relative 'services/operation_calculation'
require_relative 'services/operation_confirmation'

class App < Sinatra::Base
  set :show_exceptions, false
  set :raise_errors, false

  before { content_type :json }

  post '/operation' do
    OperationCalculation.new(json_params).call.to_json
  end

  post '/submit' do
    OperationConfirmation.new(json_params).call.to_json
  end

  error ApiError do
    status env['sinatra.error'].status
    error_body(env['sinatra.error'].message)
  end

  error StandardError do
    status 500
    error_body('Internal server error')
  end

  not_found do
    error_body('Route not found')
  end

  helpers do
    def json_params
      body = JSON.parse(request.body.read)
      raise ApiError, 'Invalid JSON body' unless body.is_a?(Hash)

      body
    rescue JSON::ParserError
      raise ApiError, 'Invalid JSON body'
    end

    def error_body(message)
      { status: 'error', message: message }.to_json
    end
  end
end
