# frozen_string_literal: true

require_relative '../config/database'
require_relative 'template'

class User < Sequel::Model
  many_to_one :template
end
