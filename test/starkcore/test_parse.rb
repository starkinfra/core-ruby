# frozen_string_literal: true

require('minitest/autorun')
require('minitest/spec')
require('json')
require('./lib/starkcore')

VerifyReply = Struct.new(:code, :body)

CONTENT = '{"event": {"id": "1"}}'

# Only the outgoing HTTP call (Net::HTTP.start) is replaced: key parsing and signature checks run for real.
describe 'StarkCore::Utils::Parse.verify' do
  let(:project) do
    StarkCore::Project.new(environment: 'sandbox', id: '5656565656565656', private_key: EllipticCurve::PrivateKey.new.toPem)
  end
  let(:private_keys) { [EllipticCurve::PrivateKey.new, EllipticCurve::PrivateKey.new, EllipticCurve::PrivateKey.new] }
  let(:signature) { EllipticCurve::Ecdsa.sign(CONTENT, private_keys[1]).toBase64 }

  before do
    StarkCore::Utils::Cache.starkbank_public_key = nil
  end
  after do
    StarkCore::Utils::Cache.starkbank_public_key = nil
  end

  def reply_body(keys)
    { 'publicKeys' => keys.map { |key| { 'content' => key.publicKey.toPem } } }.to_json
  end

  def verify(keys)
    sent = []
    http = Object.new
    http.define_singleton_method(:request) { |req| sent << req; VerifyReply.new('200', yield) }
    original_start = Net::HTTP.method(:start)
    Net::HTTP.define_singleton_method(:start) { |*_args, **_kwargs, &block| block.call(http) }
    begin
      result = StarkCore::Utils::Parse.verify(
        content: CONTENT,
        signature: signature,
        sdk_version: '0.0.0',
        api_version: 'v2',
        host: StarkCore::Utils::StarkHost::INFRA,
        user: project,
        language: 'en-US',
        timeout: 15
      )
    ensure
      Net::HTTP.define_singleton_method(:start, original_start)
    end
    [result, sent]
  end

  it 'accepts a signature made by the second key' do
    result, sent = verify(private_keys) { reply_body(private_keys) }

    expect(result).must_equal(CONTENT)
    expect(sent.length).must_equal(1)
  end

  it 'asks for ten keys' do
    _, sent = verify(private_keys) { reply_body(private_keys) }

    expect(sent[0].path).must_equal('/v2/public-key?limit=10')
  end

  it 'refetches a stale cached key and caches the newest one' do
    StarkCore::Utils::Cache.starkbank_public_key = EllipticCurve::PrivateKey.new.publicKey
    result, sent = verify(private_keys) { reply_body(private_keys) }

    expect(result).must_equal(CONTENT)
    expect(sent.length).must_equal(1)
    expect(StarkCore::Utils::Cache.starkbank_public_key.toPem).must_equal(private_keys[0].publicKey.toPem)
  end

  it 'rejects an older key once the API no longer lists it' do
    verify(private_keys) { reply_body(private_keys) }

    expect do
      verify(private_keys) { reply_body([private_keys[0]]) }
    end.must_raise(StarkCore::Error::InvalidSignatureError)
  end

  it 'checks an older key against a fresh list every time' do
    verify(private_keys) { reply_body(private_keys) }
    _, sent = verify(private_keys) { reply_body(private_keys) }

    expect(sent.length).must_equal(1)
  end

  it 'keeps the cached key when the API returns no keys' do
    StarkCore::Utils::Cache.starkbank_public_key = private_keys[0].publicKey
    expect do
      verify(private_keys) { reply_body([]) }
    end.must_raise(StarkCore::Error::InvalidSignatureError)

    expect(StarkCore::Utils::Cache.starkbank_public_key.toPem).must_equal(private_keys[0].publicKey.toPem)
  end

  it 'raises the same error when no key matches' do
    error = expect do
      verify(private_keys) { reply_body([EllipticCurve::PrivateKey.new]) }
    end.must_raise(StarkCore::Error::InvalidSignatureError)

    expect(error.message).must_equal('The provided signature and content do not match the Stark bank public key')
  end

  it 'counts exactly one refetch when no key matches' do
    count = 0
    expect do
      verify(private_keys) { count += 1; reply_body([EllipticCurve::PrivateKey.new]) }
    end.must_raise(StarkCore::Error::InvalidSignatureError)

    expect(count).must_equal(2)
  end

  it 'raises on an empty public key list' do
    expect do
      verify(private_keys) { reply_body([]) }
    end.must_raise(StarkCore::Error::InvalidSignatureError)
  end

  it 'also fills the single key cache with the newest key' do
    verify(private_keys) { reply_body(private_keys) }

    expect(StarkCore::Utils::Cache.starkbank_public_key.toPem).must_equal(private_keys[0].publicKey.toPem)
  end

  it 'uses a key set in the single key cache' do
    StarkCore::Utils::Cache.starkbank_public_key = private_keys[1].publicKey
    result, sent = verify(private_keys) { reply_body(private_keys) }

    expect(result).must_equal(CONTENT)
    expect(sent.length).must_equal(0)
  end

  it 'uses a key pinned after a fetch' do
    newest = private_keys[0]
    verify(private_keys) { reply_body(private_keys) }
    StarkCore::Utils::Cache.starkbank_public_key = private_keys[1].publicKey
    result, sent = verify(private_keys) { reply_body([newest]) }

    expect(result).must_equal(CONTENT)
    expect(sent.length).must_equal(0)
  end
end
