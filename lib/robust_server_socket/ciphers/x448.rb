# frozen_string_literal: true

require_relative 'base'

module RobustServerSocket
  class X448 < Cipher
    ALGORITHM = 'X448'
    EPHEMERAL_DER_LENGTH = 68
    INFO = 'robust-socket-token-v1-x448'
  end

  X448.register_cipher :x448
end
