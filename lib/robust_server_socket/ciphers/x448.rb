# frozen_string_literal: true

require_relative 'ecdh_cipher'

module RobustServerSocket
  class X448 < EcdhCipher
    ALGORITHM = 'X448'
    EPHEMERAL_DER_LENGTH = 68
    INFO = 'robust-socket-token-v1-x448'
  end

  X448.register_cipher :x448
end
