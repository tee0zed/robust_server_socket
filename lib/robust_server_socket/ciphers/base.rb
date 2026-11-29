# frozen_string_literal: true

require 'openssl'
require 'base64'

module RobustServerSocket
  class Cipher
    UnknownCipher = Class.new(SecurityError)
    MAX_BLOB_BYTES = 1024
    IV_LENGTH = 12
    TAG_LENGTH = 16
    KEY_LENGTH = 32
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

      def seal(plaintext, public_key_pem)
        recipient = OpenSSL::PKey.read(public_key_pem)
        raise SecurityError, 'Invalid public key' unless recipient.oid == self::ALGORITHM

        ephemeral = OpenSSL::PKey.generate_key(self::ALGORITHM)
        blob = ephemeral.public_to_der.b + gcm_seal(derive_key(ephemeral.derive(recipient)), plaintext)

        ::Base64.strict_encode64(blob)
      end

      def open(token, private_key_pem)
        ephemeral_der, iv, tag, ciphertext = split(token)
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

      private

      def split(token)
        raise SecureToken::InvalidToken, 'Invalid token format' unless token.is_a?(String) && token.match?(SecureToken::BASE64_REGEXP)

        decoded = ::Base64.strict_decode64(token)
        raise SecureToken::InvalidToken, 'Token too large' if decoded.bytesize > MAX_BLOB_BYTES
        raise SecureToken::InvalidToken, 'Invalid token' if decoded.bytesize <= header_length

        [
          decoded.byteslice(0, self::EPHEMERAL_DER_LENGTH),
          decoded.byteslice(self::EPHEMERAL_DER_LENGTH, IV_LENGTH),
          decoded.byteslice(self::EPHEMERAL_DER_LENGTH + IV_LENGTH, TAG_LENGTH),
          decoded.byteslice(header_length..-1)
        ]
      end

      def header_length
        self::EPHEMERAL_DER_LENGTH + IV_LENGTH + TAG_LENGTH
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
        OpenSSL::KDF.hkdf(shared_secret, salt: '', info: self::INFO, length: KEY_LENGTH, hash: 'SHA256')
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
