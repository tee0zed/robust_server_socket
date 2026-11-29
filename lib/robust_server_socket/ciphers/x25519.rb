# frozen_string_literal: true

require_relative 'base'

module RobustServerSocket
  class X25519 < Cipher
    ALGORITHM = 'X25519'
    EPHEMERAL_DER_LENGTH = 44
    INFO = 'robust-socket-token-v1-x25519'
  end

  X25519.register_cipher :x25519
end
