# frozen_string_literal: true

require_relative 'ecdh'

module RobustServerSocket
  module Ciphers
    class X25519 < Ecdh
      ALGORITHM = 'X25519'
      EPHEMERAL_DER_LENGTH = 44
      INFO = 'robust-socket-token-v1-x25519'
    end

    X25519.register_cipher :x25519
  end
end
