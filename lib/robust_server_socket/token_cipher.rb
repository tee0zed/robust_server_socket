# frozen_string_literal: true

require 'openssl'
require 'base64'

module RobustServerSocket
  # Opens a token sealed to this service's X25519 private key.
  # Wire format: Base64(ephemeral_public_der || iv || tag || ciphertext)
  # Key: HKDF-SHA256 over the X25519 shared secret, AES-256-GCM.
  module TokenCipher
    INFO = 'robust-socket-token-v1'
    KEY_LENGTH = 32
    IV_LENGTH = 12
    TAG_LENGTH = 16
    EPHEMERAL_DER_LENGTH = 44
    HEADER_LENGTH = EPHEMERAL_DER_LENGTH + IV_LENGTH + TAG_LENGTH
    MAX_BLOB_BYTES = 1024

    module_function

    def seal(plaintext, public_key_pem)
      recipient = OpenSSL::PKey.read(public_key_pem)
      raise SecurityError, 'Invalid public key' unless recipient.oid == 'X25519'

      ephemeral = OpenSSL::PKey.generate_key('X25519')
      key = derive_key(ephemeral.derive(recipient))

      cipher = OpenSSL::Cipher.new('aes-256-gcm')
      cipher.encrypt
      cipher.key = key
      iv = cipher.random_iv
      cipher.auth_data = INFO

      ciphertext = cipher.update(plaintext) + cipher.final
      ::Base64.strict_encode64(ephemeral.public_to_der.b + iv + cipher.auth_tag + ciphertext)
    end

    def open(token, private_key_pem)
      raise SecureToken::InvalidToken, 'Invalid token format' unless token.is_a?(String) && token.match?(SecureToken::BASE64_REGEXP)

      decoded = ::Base64.strict_decode64(token)
      raise SecureToken::InvalidToken, 'Token too large' if decoded.bytesize > MAX_BLOB_BYTES
      raise SecureToken::InvalidToken, 'Invalid token' if decoded.bytesize <= HEADER_LENGTH

      ephemeral_der = decoded.byteslice(0, EPHEMERAL_DER_LENGTH)
      iv = decoded.byteslice(EPHEMERAL_DER_LENGTH, IV_LENGTH)
      tag = decoded.byteslice(EPHEMERAL_DER_LENGTH + IV_LENGTH, TAG_LENGTH)
      ciphertext = decoded.byteslice(HEADER_LENGTH..-1)

      key = derive_key(read_private_key(private_key_pem).derive(read_ephemeral(ephemeral_der)))

      cipher = OpenSSL::Cipher.new('aes-256-gcm')
      cipher.decrypt
      cipher.key = key
      cipher.iv = iv
      cipher.auth_tag = tag
      cipher.auth_data = INFO

      (cipher.update(ciphertext) + cipher.final).force_encoding('UTF-8')
    rescue OpenSSL::PKey::PKeyError, OpenSSL::Cipher::CipherError, ArgumentError
      raise SecureToken::InvalidToken, 'Invalid token'
    end

    def read_private_key(pem)
      key = OpenSSL::PKey.read(pem)
      raise SecurityError, 'Invalid private key' unless x25519_private?(key)

      key
    rescue OpenSSL::PKey::PKeyError => e
      raise SecurityError, "Invalid private key: #{e.message}"
    end

    def x25519_private?(key)
      key.oid == 'X25519' && holds_private_key?(key)
    end

    def holds_private_key?(key)
      !key.raw_private_key.nil?
    rescue OpenSSL::PKey::PKeyError
      false
    end

    def read_ephemeral(der)
      key = OpenSSL::PKey.read(der)
      raise OpenSSL::PKey::PKeyError, 'invalid ephemeral key' unless key.oid == 'X25519' && !holds_private_key?(key)

      key
    end

    def derive_key(shared_secret)
      OpenSSL::KDF.hkdf(shared_secret, salt: '', info: INFO, length: KEY_LENGTH, hash: 'SHA256')
    end
  end
end
