# frozen_string_literal: true

require('minitest/autorun')
require('minitest/spec')
require('json')
require('./lib/starkcore')

class ApiClientInvoice < StarkCore::Utils::Resource
  def self.resource
    {
      resource_name: 'Invoice',
      resource_maker: proc { |json| ApiClientInvoice.new(json['id']) }
    }
  end
end

ApiClientReply = Struct.new(:code, :body)

describe 'StarkCore::ApiClient' do
  let(:private_key) { StarkCore::Key.create[0] }

  def api_client(**params)
    StarkCore::ApiClient.new(environment: 'sandbox', id: '5656565656565656', private_key: private_key, **params)
  end

  # Only the outgoing HTTP call (Net::HTTP.start) is replaced: signing and headers run for real.
  def get_invoice(user:, sent: [], reply_code: '200', reply_body: '{"invoice": {"id": "1"}}')
    http = Object.new
    http.define_singleton_method(:request) { |req| sent << req; ApiClientReply.new(reply_code, reply_body) }
    original_start = Net::HTTP.method(:start)
    Net::HTTP.define_singleton_method(:start) { |*_args, **_kwargs, &block| block.call(http) }
    begin
      StarkCore::Utils::Rest.get_id(
        **ApiClientInvoice.resource,
        sdk_version: '0.0.0',
        host: StarkCore::Utils::StarkHost::BANK,
        api_version: 'v2',
        user: user,
        language: 'en-US',
        timeout: 15,
        id: '1'
      )
    ensure
      Net::HTTP.define_singleton_method(:start, original_start)
    end
    sent
  end

  it 'builds the access id without workspace' do
    expect(api_client.access_id).must_equal('api-client/5656565656565656')
    expect(api_client(workspace_id: nil).access_id).must_equal('api-client/5656565656565656')
    expect(api_client(workspace_id: '').access_id).must_equal('api-client/5656565656565656')
  end

  it 'builds the access id with workspace' do
    expect(api_client(workspace_id: '4848484848484848').access_id).must_equal('api-client/5656565656565656/workspace/4848484848484848')
  end

  it 'replaces the workspace in a copy' do
    original = api_client(workspace_id: '4848484848484848')
    replaced = StarkCore::ApiClient.replace(original, '1212121212121212')

    expect(replaced).must_be_instance_of(StarkCore::ApiClient)
    expect(replaced.id).must_equal(original.id)
    expect(replaced.environment).must_equal(original.environment)
    expect(replaced.pem).must_equal(original.pem)
    expect(replaced.workspace_id).must_equal('1212121212121212')
    expect(original.workspace_id).must_equal('4848484848484848')
    expect(original.access_id).must_equal('api-client/5656565656565656/workspace/4848484848484848')
  end

  it 'signs the request when given as the user of a call' do
    user = api_client(workspace_id: '4848484848484848')
    sent = get_invoice(user: user)

    expect(sent.length).must_equal(1)
    expect(sent[0]['Access-Id']).must_equal(user.access_id)
    expect(sent[0]['Access-Signature'].to_s).wont_be_empty
  end

  it 'signs the request when set as the default user of the SDK' do
    original_user = StarkCore.user
    StarkCore.user = api_client
    begin
      sent = get_invoice(user: nil)
    ensure
      StarkCore.user = original_user
    end

    expect(sent.length).must_equal(1)
    expect(sent[0]['Access-Id']).must_equal('api-client/5656565656565656')
  end

  it 'raises on invalid private key' do
    expect { api_client(private_key: 'invalid') }.must_raise(ArgumentError)
  end

  it 'raises on invalid environment' do
    expect { api_client(environment: 'invalid') }.must_raise(ArgumentError)
  end

  it 'raises the API error after sending the request' do
    sent = []
    error = expect do
      get_invoice(user: api_client(workspace_id: '4848484848484848'), sent: sent, reply_code: '400',
                  reply_body: '{"errors": [{"code": "invalidCredentials", "message": "refused"}]}')
    end.must_raise(StarkCore::Error::InputErrors)

    expect(sent.length).must_equal(1)
    expect(error.errors.map(&:code)).must_equal(['invalidCredentials'])
  end
end
