# frozen_string_literal: true

require('minitest/autorun')
require('minitest/spec')
require('json')
require('./lib/starkcore')

VerifyReply = Struct.new(:code, :body)

CONTENT = '{"event": {"id": "1"}}'

MALFORMED_PEM = "-----BEGIN PUBLIC KEY-----\nAAAA\n-----END PUBLIC KEY-----\n"

RSA_PEM = <<~PEM
  -----BEGIN PUBLIC KEY-----
  MIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEAqDTx4h/lyuEb6KjMSAUs
  VvRHL9g+imOmtkeX5OdfzTnQTXVwR6vx+WCyOdD3NfVveE+Zu3DEzZ+MZp9IQFHu
  bN7dZmswDemHRah2i4/9UKk+sTajlfb7n+Z9jdv5Cr1dZpefqPzrGSK2UOwSOyMW
  dCRYCVPc6L20kt7ERU861HHwMuIjHyK83mXs32bbu23xNgcVxPQUzTnQR7ewCuBe
  AGPowrwD+iEuqJNvNPD/eQ7tKjDBkYlzkIpugvOzy3DwQIs/TbWBZhTaImyHp4ge
  /0ietyvodJEP0QfNPjGkxMxjtduWtMFvAkgF6p+F1CeS/SSxb36EzNjJOjFKK7KX
  8wIDAQAB
  -----END PUBLIC KEY-----
PEM

P256_PEM = <<~PEM
  -----BEGIN PUBLIC KEY-----
  MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAEKjavTzHDqocFh2niRqG+DVszmDI2
  eyoylC8JtPp6spg8V2cKObYhgWdMQLHbP0dmXtiW0koHXUt79LkAbhAFIA==
  -----END PUBLIC KEY-----
PEM

DER_VECTOR_PEM = <<~PEM
  -----BEGIN PUBLIC KEY-----
  MFYwEAYHKoZIzj0CAQYFK4EEAAoDQgAEtC0tn1j4u57413grGOs7xzBuR2jExDV/
  Mi/+C7SlvqVJzq40LuyimchdOqB2zn65KFBvsU6o07p+UD2unk7sPQ==
  -----END PUBLIC KEY-----
PEM

# Real signature of CONTENT by DER_VECTOR_PEM and the variants of its DER encoding.
DER_VALID = 'MEUCIQCByJr2/iveZUIdiv1Z5tMnVczIUmCvC7D0UVcRU3JiegIgb3gG/Sz4BJXnr6dEkJCEtL5zehqS9kdlKtHi3TSIlzQ='
DER_HIGH_S = 'MEYCIQCByJr2/iveZUIdiv1Z5tMnVczIUmCvC7D0UVcRU3JiegIhAJCH+QLTB/tqGFBYu29ve0n8O2LMHFJY1pUAe6+braoN'
DER_EXTRA_CONTENT = {
  'bytes after the sequence' => 'MEUCIQCByJr2/iveZUIdiv1Z5tMnVczIUmCvC7D0UVcRU3JiegIgb3gG/Sz4BJXnr6dEkJCEtL5zehqS9kdlKtHi3TSIlzQFAA==',
  'a third element inside the sequence' => 'MEgCIQCByJr2/iveZUIdiv1Z5tMnVczIUmCvC7D0UVcRU3JiegIgb3gG/Sz4BJXnr6dEkJCEtL5zehqS9kdlKtHi3TSIlzQCAQE=',
  'three integers' => 'MAkCAQECAQECAQE=',
  'two integers and a null' => 'MAYCAQECAQEFAA=='
}.freeze
# Cryptographically valid, but not the minimal DER encoding of DER_VALID.
DER_NON_MINIMAL = {
  'an unnecessary leading zero in s' => 'MEYCIQCByJr2/iveZUIdiv1Z5tMnVczIUmCvC7D0UVcRU3JiegIhAG94Bv0s+ASV56+nRJCQhLS+c3oakvZHZSrR4t00iJc0',
  # starkbank-ecdsa 2.0.0 already fails to read this one, so it is a guard and not a case the canonical comparison catches.
  'the long form of the sequence length' => 'MIFFAiEAgcia9v4r3mVCHYr9WebTJ1XMyFJgrwuw9FFXEVNyYnoCIG94Bv0s+ASV56+nRJCQhLS+c3oakvZHZSrR4t00iJc0'
}.freeze

ED25519_PEM = <<~PEM
  -----BEGIN PUBLIC KEY-----
  MCowBQYDK2VwAyEAs9E7Y2AxH+tYiYhyW0i1LQO5AxyF6jDC/Vf4elLI1Nw=
  -----END PUBLIC KEY-----
PEM

# Only the outgoing HTTP call (Net::HTTP.start) is replaced: key parsing and signature checks run for real.
describe 'StarkCore::Utils::Parse.verify' do
  let(:project) do
    StarkCore::Project.new(environment: 'sandbox', id: '5656565656565656', private_key: EllipticCurve::PrivateKey.new.toPem)
  end
  let(:keys) { Array.new(10) { EllipticCurve::PrivateKey.new } }

  before do
    StarkCore::Utils::Cache.starkbank_public_key = nil
  end
  after do
    StarkCore::Utils::Cache.starkbank_public_key = nil
  end

  def sign(key, content = CONTENT)
    EllipticCurve::Ecdsa.sign(content, key).toBase64
  end

  def listed(item)
    return { 'content' => item } if item.is_a?(String)
    return item unless item.respond_to?(:publicKey)

    { 'content' => item.publicKey.toPem }
  end

  def reply_body(items)
    { 'publicKeys' => items.map { |item| listed(item) } }.to_json
  end

  def cached_pem
    StarkCore::Utils::Cache.starkbank_public_key&.toPem
  end

  def request_arguments
    {
      sdk_version: '0.0.0',
      api_version: 'v2',
      host: StarkCore::Utils::StarkHost::INFRA,
      user: project,
      language: 'en-US',
      timeout: 15
    }
  end

  def stubbed_http(status, reply)
    sent = []
    http = Object.new
    http.define_singleton_method(:request) { |req| sent << req; VerifyReply.new(status, reply.call) }
    original_start = Net::HTTP.method(:start)
    Net::HTTP.define_singleton_method(:start) { |*_args, **_kwargs, &block| block.call(http) }
    begin
      result = yield
    ensure
      Net::HTTP.define_singleton_method(:start, original_start)
    end
    [result, sent]
  end

  def verify(signature, content: CONTENT, status: '200', &reply)
    stubbed_http(status, reply) do
      StarkCore::Utils::Parse.verify(content: content, signature: signature, **request_arguments)
    end
  end

  def stub_singleton(target, name, replacement)
    original = target.method(name)
    target.define_singleton_method(name, &replacement)
    yield
  ensure
    target.define_singleton_method(name, original)
  end

  def count_parses(&block)
    count = 0
    original = EllipticCurve::PublicKey.method(:fromPem)
    counter = proc { |pem| count += 1; original.call(pem) }
    stub_singleton(EllipticCurve::PublicKey, :fromPem, counter, &block)
    count
  end

  it 'fetches ten keys once and parses only the three needed when the third key signed' do
    result = nil
    sent = nil
    parses = count_parses { result, sent = verify(sign(keys[2])) { reply_body(keys) } }

    expect(result).must_equal(CONTENT)
    expect(sent.length).must_equal(1)
    expect(sent[0].path).must_equal('/v2/public-key?limit=10')
    expect(parses).must_equal(3)
  end

  it 'uses the cached key without any request or parsing' do
    StarkCore::Utils::Cache.starkbank_public_key = keys[1].publicKey
    sent = nil
    parses = count_parses { _, sent = verify(sign(keys[1])) { reply_body(keys) } }

    expect(sent.length).must_equal(0)
    expect(parses).must_equal(0)
  end

  it 'refetches a stale cached key and caches the first listed key' do
    StarkCore::Utils::Cache.starkbank_public_key = EllipticCurve::PrivateKey.new.publicKey
    result, sent = verify(sign(keys[1])) { reply_body(keys) }

    expect(result).must_equal(CONTENT)
    expect(sent.length).must_equal(1)
    expect(cached_pem).must_equal(keys[0].publicKey.toPem)
  end

  it 'rejects an older key once the API no longer lists it' do
    verify(sign(keys[1])) { reply_body(keys) }

    expect { verify(sign(keys[1])) { reply_body([keys[0]]) } }.must_raise(StarkCore::Error::InvalidSignatureError)
  end

  it 'fetches once and raises when no key matches' do
    requests = 0
    error = expect { verify(sign(keys[2])) { requests += 1; reply_body(keys[0..1]) } }
            .must_raise(StarkCore::Error::InvalidSignatureError)

    expect(error.message).must_equal('The provided signature and content do not match the Stark bank public key')
    expect(requests).must_equal(1)
  end

  it 'rejects tampered content with a valid signature' do
    expect do
      verify(sign(keys[0]), content: '{"event": {"id": "2"}}') { reply_body(keys) }
    end.must_raise(StarkCore::Error::InvalidSignatureError)
  end

  it 'discards the cached key when the API lists no key' do
    StarkCore::Utils::Cache.starkbank_public_key = keys[0].publicKey

    expect { verify(sign(keys[1])) { reply_body([]) } }.must_raise(StarkCore::Error::InvalidSignatureError)
    expect(cached_pem).must_be_nil
  end

  it 'discards the cached key when no listed key is usable' do
    StarkCore::Utils::Cache.starkbank_public_key = keys[0].publicKey

    expect do
      verify(sign(keys[1])) { reply_body([RSA_PEM, P256_PEM, MALFORMED_PEM]) }
    end.must_raise(StarkCore::Error::InvalidSignatureError)
    expect(cached_pem).must_be_nil
  end

  it 'survives fifty parallel verifications with a cold cache' do
    signed = sign(keys[2])
    results = []
    errors = []
    lock = Mutex.new
    stubbed_http('200', proc { reply_body(keys) }) do
      Array.new(50) do
        Thread.new do
          result = StarkCore::Utils::Parse.verify(content: CONTENT, signature: signed, **request_arguments)
          lock.synchronize { results << result }
        rescue Exception => error # rubocop:disable Lint/RescueException
          lock.synchronize { errors << error }
        end
      end.each(&:join)
    end

    expect(errors).must_equal([])
    expect(results).must_equal([CONTENT] * 50)
  end

  describe 'unusable listed keys' do
    def der_variants
      der = EllipticCurve::Utils::Binary.byteStringFromBase64(keys[0].publicKey.toPem.lines[1..-2].join)
      wrap = ->(bytes) { "-----BEGIN PUBLIC KEY-----\n#{[bytes].pack('m0')}\n-----END PUBLIC KEY-----\n" }
      [
        wrap.call(der[0...-1] + (der[-1].ord ^ 1).chr),
        wrap.call(der[0...40]),
        wrap.call('x' * 88),
        'not a pem'
      ]
    end

    it 'skips an unusable key at the first, middle and last position' do
      [[0, MALFORMED_PEM], [4, RSA_PEM], [9, ED25519_PEM], [0, P256_PEM], *der_variants.map { |pem| [0, pem] }].each do |index, pem|
        items = keys[0..8].dup.insert(index, pem)
        result, = verify(sign(keys[6])) { reply_body(items) }

        expect(result).must_equal(CONTENT)
      end
    end

    it 'skips a list item without content or that is not an object' do
      result, = verify(sign(keys[1])) { reply_body([{}, 7, keys[1]]) }

      expect(result).must_equal(CONTENT)
    end

    it 'caches only the first usable key' do
      verify(sign(keys[1])) { reply_body([P256_PEM, RSA_PEM, keys[0], keys[1]]) }

      expect(cached_pem).must_equal(keys[0].publicKey.toPem)
    end

    it 'does not swallow an Interrupt raised while parsing a key' do
      stub_singleton(EllipticCurve::PublicKey, :fromPem, proc { |_pem| raise(Interrupt) }) do
        expect { verify(sign(keys[0])) { reply_body(keys) } }.must_raise(Interrupt)
      end
    end

    it 'does not swallow a SystemExit raised while reading the signature' do
      stub_singleton(EllipticCurve::Signature, :fromBase64, proc { |_signature| raise(SystemExit) }) do
        expect { verify(sign(keys[0])) { reply_body(keys) } }.must_raise(SystemExit)
      end
    end
  end

  describe 'malformed signatures' do
    it 'raises InvalidSignatureError without any request, with a cold or warm cache' do
      vectors = [nil, '', 'not-a-signature'] + %w[3045022100 30060401aa0401bb 300a30030201013003020102].map do |hex|
        Base64.strict_encode64([hex].pack('H*'))
      end
      [nil, keys[0].publicKey].each do |cached|
        StarkCore::Utils::Cache.starkbank_public_key = cached
        vectors.each do |malformed|
          requests = 0
          expect { verify(malformed) { requests += 1; reply_body(keys) } }.must_raise(StarkCore::Error::InvalidSignatureError)
          expect(requests).must_equal(0)
        end
      end
    end
  end

  describe 'canonical DER signatures' do
    DER_EXTRA_CONTENT.merge(DER_NON_MINIMAL).each do |name, signature|
      it "rejects #{name} without any request, with a cold or warm cache" do
        [nil, DER_VECTOR_PEM].each do |cached|
          StarkCore::Utils::Cache.starkbank_public_key = cached && EllipticCurve::PublicKey.fromPem(cached)
          requests = 0
          error = expect { verify(signature) { requests += 1; reply_body([DER_VECTOR_PEM]) } }
                  .must_raise(StarkCore::Error::InvalidSignatureError)

          expect(error.message).must_equal('The provided signature is not valid')
          expect(requests).must_equal(0)
        end
      end
    end

    it 'accepts the real signature and its high-s twin with one request' do
      [DER_VALID, DER_HIGH_S].each do |signature|
        StarkCore::Utils::Cache.starkbank_public_key = nil
        result, sent = verify(signature) { reply_body([DER_VECTOR_PEM]) }

        expect(result).must_equal(CONTENT)
        expect(sent.length).must_equal(1)
      end
    end

    it 'accepts fifty signatures produced by the library for random keys and messages' do
      50.times do |index|
        key = EllipticCurve::PrivateKey.new
        content = "{\"event\": {\"id\": \"#{index}-#{rand(10**9)}\"}}"
        StarkCore::Utils::Cache.starkbank_public_key = nil
        result, sent = verify(sign(key, content), content: content) { reply_body([key]) }

        expect(result).must_equal(content)
        expect(sent.length).must_equal(1)
      end
    end

    it 'does not reject a short canonical signature structurally' do
      signature = EllipticCurve::Signature.new(1, 1).toBase64
      requests = 0
      error = expect { verify(signature) { requests += 1; reply_body(keys) } }
              .must_raise(StarkCore::Error::InvalidSignatureError)

      expect(error.message).must_equal('The provided signature and content do not match the Stark bank public key')
      expect(requests).must_equal(1)
    end
  end

  describe 'transport and contract errors' do
    before do
      StarkCore::Utils::Cache.starkbank_public_key = keys[0].publicKey
    end

    it 'raises InternalServerError on HTTP 500 and keeps the cached key' do
      expect { verify(sign(keys[1]), status: '500') { '' } }.must_raise(StarkCore::Error::InternalServerError)
      expect(cached_pem).must_equal(keys[0].publicKey.toPem)
    end

    it 'lets a connection error through and keeps the cached key' do
      expect { verify(sign(keys[1])) { raise(Errno::ECONNREFUSED) } }.must_raise(Errno::ECONNREFUSED)
      expect(cached_pem).must_equal(keys[0].publicKey.toPem)
    end

    it 'raises UnknownError when the response has no list of publicKeys and keeps the cached key' do
      ['{}', { 'publicKeys' => 'abc' }.to_json, '[]', '<html>bad gateway</html>'].each do |body|
        expect { verify(sign(keys[1])) { body } }.must_raise(StarkCore::Error::UnknownError)
        expect(cached_pem).must_equal(keys[0].publicKey.toPem)
      end
    end
  end

  describe 'public interface' do
    it 'exposes the same public methods as before' do
      expect(StarkCore::Utils::Parse.singleton_methods.sort).must_equal(
        %i[get_public_key_pem parse_and_verify verify verify_signature]
      )
    end

    it 'raises IndexError from get_public_key_pem when the list is empty' do
      expect do
        stubbed_http('200', proc { reply_body([]) }) { StarkCore::Utils::Parse.get_public_key_pem(**request_arguments) }
      end.must_raise(IndexError)
    end
  end
end
