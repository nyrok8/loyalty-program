# frozen_string_literal: true

require 'sequel'

DB = Sequel.connect(
  ENV.fetch('DATABASE_URL') { "sqlite://#{File.expand_path('../db/test.db', __dir__)}" }
)
