# frozen_string_literal: true

require_relative '../config/database'
require_relative 'user'

class Operation < Sequel::Model
  many_to_one :user
end
