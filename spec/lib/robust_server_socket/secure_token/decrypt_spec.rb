# frozen_string_literal: true

require 'spec_helper'
require './lib/robust_server_socket/secure_token/decrypt'

RSpec.describe RobustServerSocket::SecureToken::Decrypt, stub_configuration: true do
  include_context :configuration

  describe '.call' do
    let(:original_text) { 'Hello, world!' }
    let(:encrypted_token) { RobustServerSocket::Ciphers::X25519.seal(original_text, private_key.public_to_pem) }
    let(:fake_token) { 'Fake Token' }

    it 'decrypts a token correctly' do
      decrypted_text = described_class.call(encrypted_token)
      expect(decrypted_text).to eq(original_text)
    end

    it 'returns nil when decryption fails' do
      expect { described_class.call(fake_token) }.to raise_error(RobustServerSocket::SecureToken::InvalidToken)
    end
  end

  describe '#private_key' do
    it 'returns the configured private key pem' do
      expect(described_class.send(:private_key_pem)).to eq(private_key.private_to_pem)
    end
  end
end
