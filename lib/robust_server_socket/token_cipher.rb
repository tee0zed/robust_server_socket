# frozen_string_literal: true

require 'openssl'
require 'base64'

module RobustServerSocket
  # A named asymmetric token scheme. Built-ins are X25519 and X448.
  # Register your own with CipherRegistry.register(:name, scheme).
  # A scheme answers open(token, private_key_pem) and read_private_key(pem).
  module CipherRegistry
    UnknownCipher = Class.new(SecurityError)

    @schemes = {}

    class << self
      def register(name, scheme)
        raise ArgumentError, 'cipher name must be a Symbol' unless name.is_a?(Symbol)
        raise ArgumentError, 'cipher must answer open and read_private_key' unless scheme.respond_to?(:open) && scheme.respond_to?(:read_private_key)

        @schemes[name] = scheme
        name
      end

      def fetch(name)
        @schemes.fetch(name.to_sym) { raise UnknownCipher, "Unknown cipher: #{name}" }
      end

      def registered?(name)
        @schemes.key?(name.to_sym)
      end
    end
  end

  module EcdhCipher
    IV_LENGTH = 12
    TAG_LENGTH = 16
    KEY_LENGTH = 32
    MAX_BLOB_BYTES = 1024

    def self.build(algorithm, ephemeral_der_length)
      Module.new do
        extend self

        const_set(:ALGORITHM, algorithm)
        const_set(:EPHEMERAL_DER_LENGTH, ephemeral_der_length)
        const_set(:HEADER_LENGTH, ephemeral_der_length + IV_LENGTH + TAG_LENGTH)
        const_set(:INFO, "robust-socket-token-v1-#{algorithm.downcase}")

        def seal(plaintext, public_key_pem)
          recipient = OpenSSL::PKey.read(public_key_pem)
          raise SecurityError, 'Invalid public key' unless recipient.oid == self::ALGORITHM

          ephemeral = OpenSSL::PKey.generate_key(self::ALGORITHM)
          blob = ephemeral.public_to_der.b + gcm_seal(derive_key(ephemeral.derive(recipient)), plaintext)

          ::Base64.strict_encode64(blob)
        end

        def open(token, private_key_pem)
          raise SecureToken::InvalidToken, 'Invalid token format' unless token.is_a?(String) && token.match?(SecureToken::BASE64_REGEXP)

          decoded = ::Base64.strict_decode64(token)
          raise SecureToken::InvalidToken, 'Token too large' if decoded.bytesize > EcdhCipher::MAX_BLOB_BYTES
          raise SecureToken::InvalidToken, 'Invalid token' if decoded.bytesize <= self::HEADER_LENGTH

          ephemeral_der = decoded.byteslice(0, self::EPHEMERAL_DER_LENGTH)
          iv = decoded.byteslice(self::EPHEMERAL_DER_LENGTH, EcdhCipher::IV_LENGTH)
          tag = decoded.byteslice(self::EPHEMERAL_DER_LENGTH + EcdhCipher::IV_LENGTH, EcdhCipher::TAG_LENGTH)
          ciphertext = decoded.byteslice(self::HEADER_LENGTH..-1)
          key = derive_key(read_private_key(private_key_pem).derive(read_ephemeral(ephemeral_der)))

          gcm_open(key, iv, tag, ciphertext)
        rescue OpenSSL::PKey::PKeyError, OpenSSL::Cipher::CipherError, ArgumentError
          raise SecureToken::InvalidToken, 'Invalid token'
        end

        def read_private_key(pem)
          key = OpenSSL::PKey.read(pem)
          raise SecurityError, 'Invalid private key' unless private_key?(key)

          key
        rescue OpenSSL::PKey::PKeyError => e
          raise SecurityError, "Invalid private key: #{e.message}"
        end

        def private_key?(key)
          key.oid == self::ALGORITHM && holds_private_key?(key)
        end

        def holds_private_key?(key)
          !key.raw_private_key.nil?
        rescue OpenSSL::PKey::PKeyError
          false
        end

        def read_ephemeral(der)
          key = OpenSSL::PKey.read(der)
          raise OpenSSL::PKey::PKeyError, 'invalid ephemeral key' unless key.oid == self::ALGORITHM && !holds_private_key?(key)

          key
        end

        def derive_key(shared_secret)
          OpenSSL::KDF.hkdf(shared_secret, salt: '', info: self::INFO, length: EcdhCipher::KEY_LENGTH, hash: 'SHA256')
        end

        def gcm_seal(key, plaintext)
          cipher = OpenSSL::Cipher.new('aes-256-gcm')
          cipher.encrypt
          cipher.key = key
          iv = cipher.random_iv
          cipher.auth_data = self::INFO
          ciphertext = cipher.update(plaintext) + cipher.final

          iv + cipher.auth_tag + ciphertext
        end

        def gcm_open(key, iv, tag, ciphertext)
          cipher = OpenSSL::Cipher.new('aes-256-gcm')
          cipher.decrypt
          cipher.key = key
          cipher.iv = iv
          cipher.auth_tag = tag
          cipher.auth_data = self::INFO

          (cipher.update(ciphertext) + cipher.final).force_encoding('UTF-8')
        end
      end
    end
  end

  X25519 = EcdhCipher.build('X25519', 44)
  X448 = EcdhCipher.build('X448', 68)

  CipherRegistry.register(:x25519, X25519)
  CipherRegistry.register(:x448, X448)

  module TokenCipher
    module_function

    def seal(plaintext, public_key_pem, cipher: :x25519)
      CipherRegistry.fetch(cipher).seal(plaintext, public_key_pem)
    end

    def open(token, private_key_pem, cipher: :x25519)
      CipherRegistry.fetch(cipher).open(token, private_key_pem)
    end

    def read_private_key(pem, cipher: :x25519)
      CipherRegistry.fetch(cipher).read_private_key(pem)
    end
  end
end
