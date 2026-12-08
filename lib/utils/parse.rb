# frozen_string_literal: true

require('json')
require('starkbank-ecdsa')
require_relative('api')
require_relative('cache')
require_relative('request')
require_relative('../error')

module StarkCore
  module Utils
    module Parse
      def self.parse_and_verify(content:, signature:, sdk_version:, api_version:, 
                                host:, resource: nil, user:, language:, timeout:, key: nil)
        content = verify(content: content, signature: signature, sdk_version: sdk_version, 
                          api_version: api_version, host: host, user: user, language: language, 
                          timeout: timeout)
        json = JSON.parse(content)
        json = JSON.parse(content)[key] unless key.nil?

        StarkCore::Utils::API.from_api_json(resource[:resource_maker], json)
      end

      def self.verify(content:, signature:, sdk_version:, api_version:, host:, 
                      user:, language:, timeout:)
        begin
          signature = EllipticCurve::Signature.fromBase64(signature)
        rescue
          raise(StarkCore::Error::InvalidSignatureError, 'The provided signature is not valid')
        end

        if verify_signature(content: content, signature: signature, sdk_version: sdk_version, 
                            host: host, api_version: api_version, user: user, 
                            language: language, timeout: timeout)
          return content
        end

        if verify_signature(content: content, signature: signature, sdk_version: sdk_version, 
                            host: host, api_version: api_version, user: user, 
                            language: language, timeout: timeout, refresh: true)
          return content
        end

        raise(StarkCore::Error::InvalidSignatureError, 'The provided signature and content do not match the Stark bank public key')
      end

      def self.verify_signature(content:, signature:, sdk_version:, host:, api_version:,
                                user:, language:, timeout:, refresh: false)
        public_keys = get_public_key_pems(
          sdk_version: sdk_version,
          host: host,
          api_version: api_version,
          user: user,
          language: language,
          timeout: timeout,
          refresh: refresh
        )
        return public_keys.any? { |public_key| EllipticCurve::Ecdsa.verify(content, signature, public_key) }
      end

      def self.get_public_key_pem(sdk_version:, host:, api_version:, user:, language:, timeout:, refresh: false, **query)
        return get_public_key_pems(
          sdk_version: sdk_version,
          host: host,
          api_version: api_version,
          user: user,
          language: language,
          timeout: timeout,
          refresh: refresh,
          **query
        ).fetch(0)
      end

      def self.get_public_key_pems(sdk_version:, host:, api_version:, user:, language:, timeout:, refresh: false, **query)
        # Only the newest key is cached: an older key is trusted only while a fresh /public-key still lists it.
        public_key = StarkCore::Utils::Cache.starkbank_public_key
        return [public_key] unless (public_key.nil? || refresh)

        pems = StarkCore::Utils::Rest.get_raw(
          sdk_version: sdk_version,
          host: host,
          api_version: api_version,
          path: "public-key",
          user: user,
          language: language,
          timeout: timeout,
          query: {"limit": 10},
          prefix: nil,
          raiseException: true
        ).json['publicKeys']
        public_keys = pems.map { |pem| EllipticCurve::PublicKey.fromPem(pem['content']) }
        StarkCore::Utils::Cache.starkbank_public_key = public_keys.first unless public_keys.empty?
        return public_keys
      end
    end
  end
end
