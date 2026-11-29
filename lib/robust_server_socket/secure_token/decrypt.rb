# frozen_string_literal: true

module RobustServerSocket
  module SecureToken
    module Decrypt
      class << self
        def call(token)
          TokenCipher.open(token, private_key_pem, cipher: RobustServerSocket.configuration.cipher)
        end

        # Clear cached private key (useful for hot reloading in development)
        def clear_private_key_cache!
          @private_key_pem = nil
        end

        private

        def private_key_pem
          @private_key_pem ||= RobustServerSocket.configuration.private_key
        end
      end
    end
  end
end
