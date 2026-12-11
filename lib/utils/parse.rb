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
          der = EllipticCurve::Utils::Binary.byteStringFromBase64(signature)
          signature = EllipticCurve::Signature.fromBase64(signature)
          # fromBase64 drops extra elements and trailing bytes and accepts non-integer r and s: only the canonical
          # encoding of what it decoded, byte for byte, is a signature
          raise(ArgumentError) unless signature.toDer == der
        rescue Exception => error # rubocop:disable Lint/RescueException
          raise unless ecdsa_error?(error)

          raise(StarkCore::Error::InvalidSignatureError, 'The provided signature is not valid')
        end

        cached = StarkCore::Utils::Cache.starkbank_public_key
        return content if !cached.nil? && EllipticCurve::Ecdsa.verify(content, signature, cached)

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
        ).to_a.fetch(0)
      end

      def self.get_public_key_pems(sdk_version:, host:, api_version:, user:, language:, timeout:, refresh: false, **query)
        # Only the newest key is cached: an older key is trusted only while a fresh /public-key still lists it.
        public_key = StarkCore::Utils::Cache.starkbank_public_key
        return [public_key] unless (public_key.nil? || refresh)

        response = StarkCore::Utils::Rest.get_raw(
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
        )
        pems = public_key_items(response)
        return Enumerator.new do |yielder|
          usable = false
          pems.each do |pem|
            public_key = parse_public_key(pem)
            next if public_key.nil?

            StarkCore::Utils::Cache.starkbank_public_key = public_key unless usable
            usable = true
            yielder << public_key
          end
          StarkCore::Utils::Cache.starkbank_public_key = nil unless usable
        end
      end

      def self.public_key_items(response)
        begin
          body = response.json
        rescue JSON::ParserError
          raise(StarkCore::Error::UnknownError, 'The public-key response is not valid JSON')
        end
        items = body['publicKeys'] if body.is_a?(Hash)
        return items if items.is_a?(Array)

        raise(StarkCore::Error::UnknownError, 'The public-key response has no list of publicKeys')
      end

      def self.parse_public_key(pem_item)
        begin
          public_key = EllipticCurve::PublicKey.fromPem(pem_item['content'])
        rescue Exception => error # rubocop:disable Lint/RescueException
          raise unless ecdsa_error?(error)

          return nil
        end
        return public_key if public_key.curve.name == EllipticCurve::Curve::SECP256K1.name

        nil
      end

      def self.ecdsa_error?(error)
        # starkbank-ecdsa raises a bare Exception (not a StandardError) for malformed DER/PEM; anything else
        # (Interrupt, SystemExit, NoMemoryError...) must keep propagating.
        error.instance_of?(Exception) || error.is_a?(StandardError)
      end

      private_class_method :get_public_key_pems, :public_key_items, :parse_public_key, :ecdsa_error?
    end
  end
end
