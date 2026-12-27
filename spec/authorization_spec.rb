# frozen_string_literal: true

require 'spec_helper'

describe Acme::Client::Resources::Authorization do
  let(:private_key) { generate_private_key }
  let(:client) do
    client = Acme::Client.new(private_key: private_key, directory: DIRECTORY_URL)
    client.new_account(contact: 'mailto:info@example.com', terms_of_service_agreed: true)
    client
  end

  let(:order) do
    client.new_order(identifiers: [{ type: 'dns', value: 'example.com' }])
  end
  let(:authorization) { client.authorization(url: order.authorization_urls.first) }

  context 'deactivate' do
    it 'successfully deactive the authorization', vcr: { cassette_name: 'authorization_deactivate' } do
      expect(authorization.status).to eq('pending')
      expect { authorization.deactivate }.not_to raise_error
      expect(authorization.status).to eq('deactivated')
    end
  end

  context 'challenges' do
    it 'returns the challenges', vcr: { cassette_name: 'authorization_challenges' } do
      expect(authorization.challenges).to all(be_kind_of(Acme::Client::Resources::Challenges::Base))
    end

    it 'returns the HTTP challenge', vcr: { cassette_name: 'authorization_http_challenge' } do
      expect(authorization.http).to be_a(Acme::Client::Resources::Challenges::HTTP01)
    end

    it 'returns the DNS challenge', vcr: { cassette_name: 'authorization_dns_challenge' } do
      expect(authorization.dns).to be_a(Acme::Client::Resources::Challenges::DNS01)
    end

    it 'returns the DNS account challenge', vcr: { cassette_name: 'authorization_dns_account_challenge' } do
      challenge = authorization.dns_account
      expect(challenge).to be_a(Acme::Client::Resources::Challenges::DNSAccount01)

      expect(challenge.record_name).to eq('_jn322n6un75fspyf._acme-challenge')

      expected_content = Acme::Client::Util.urlsafe_base64(
        OpenSSL::Digest::SHA256.digest(challenge.key_authorization)
      )
      expect(challenge.record_content).to eq(expected_content)
    end
  end

  context 'reload' do
    it 'successfully reload the authorization', vcr: { cassette_name: 'authorization_reload' } do
      expect { authorization.reload }.not_to raise_error
      expect(authorization.url).not_to be_nil
    end

    it 'returns the reloaded challenges' do
      client = instance_double(Acme::Client)
      authorization, reloaded = %w(pending valid).map do |status|
        challenges = %w(http-01 dns-01 dns-account-01).map do |type|
          { 'type' => type, 'status' => status, 'url' => "https://127.0.0.1/#{type}/1", 'token' => 'token' }
        end
        described_class.new(
          client,
          url: 'https://127.0.0.1/authz/1',
          status: status,
          expires: nil,
          identifier: { 'type' => 'dns', 'value' => 'example.com' },
          challenges: challenges
        )
      end
      allow(client).to receive(:authorization).with(url: authorization.url).and_return(reloaded)

      expect { authorization.reload }
        .to change { [authorization.http, authorization.dns, authorization.dns_account].map(&:status) }
        .from(%w(pending pending pending))
        .to(%w(valid valid valid))
    end
  end
end
