# frozen_string_literal: true

ENV['RACK_ENV'] = 'test'

require 'fileutils'

test_db = File.expand_path('../tmp/test.db', __dir__)
FileUtils.mkdir_p(File.dirname(test_db))
FileUtils.cp(File.expand_path('../db/test.db', __dir__), test_db)
ENV['DATABASE_URL'] = "sqlite://#{test_db}"

require 'rack/test'
require 'json'
require_relative '../app'

module AppHelper
  def app
    App
  end
end

RSpec.configure do |config|
  config.include Rack::Test::Methods
  config.include AppHelper

  config.around do |example|
    DB.transaction(rollback: :always, auto_savepoint: true) { example.run }
  end
end
