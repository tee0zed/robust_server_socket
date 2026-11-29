# frozen_string_literal: true

module RobustServerSocket
  module Ciphers
    class Base
      UnknownCipher = Class.new(SecurityError)
      CIPHERS = []

      class << self
        def ciphers
          CIPHERS
        end

        def register_cipher(name)
          raise ArgumentError, 'cipher name must be a Symbol' unless name.is_a?(Symbol)

          CIPHERS.delete(self)
          @cipher_name = name
          CIPHERS << self
          name
        end

        def cipher_name
          @cipher_name
        end

        def fetch(name)
          found = ciphers.find { |cipher| cipher.cipher_name == name.to_sym }
          return found if found

          raise UnknownCipher, "Unknown cipher: #{name}"
        end

        def seal(_plaintext, _public_key_pem)
          raise NotImplementedError
        end

        def open(_token, _private_key_pem)
          raise NotImplementedError
        end

        def read_private_key(_pem)
          raise NotImplementedError
        end
      end
    end
  end
end
