# frozen_string_literal: true

require_relative 'ecdh'

module RobustServerSocket
  module Ciphers
    class X448 < Ecdh
      ALGORITHM = 'X448'
      EPHEMERAL_DER_LENGTH = 68
      INFO = 'robust-socket-token-v1-x448'
    end

    X448.register_cipher :x448
  end
end
