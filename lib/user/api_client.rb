# frozen_string_literal: true

require_relative('user')

module StarkCore
  # # ApiClient object
  #
  # The ApiClient object is an authentication entity for the SDK that represents an API Client.
  # All requests to the Stark Bank and Stark Infra API must be authenticated via an SDK user,
  # which must have been previously created before you can use it in this SDK. ApiClients may be
  # passed as the user parameter on each request or may be defined as the default user at the start.
  # If you are accessing a specific Workspace using ApiClient credentials, you should
  # specify the workspace ID when building the ApiClient object or by request, using
  # the ApiClient.replace(api_client, workspace_id) method, which creates a copy of the ApiClient
  # object with the altered workspace ID.
  #
  # ## Parameters (required):
  # - environment [string]: environment where the API Client is being used. ex: 'sandbox' or 'production'
  # - id [string]: unique id required to identify the API Client. ex: '5656565656565656'
  # - private_key [string]: PEM string of the private key linked to the API Client.
  #
  # ## Parameters (optional):
  # - workspace_id [string, default nil]: unique id of the accessed Workspace, if any. nil and '' mean no Workspace. ex: '4848484848484848'
  #
  # ## Attributes (return-only):
  # - pem [string]: private key in pem format.
  class ApiClient < StarkCore::User
    attr_reader :workspace_id
    def initialize(id:, environment:, private_key:, workspace_id: nil)
      super(environment, id, private_key)
      @workspace_id = workspace_id
    end

    def access_id
      return "api-client/#{@id}" if @workspace_id.to_s.empty?

      return "api-client/#{@id}/workspace/#{@workspace_id}"
    end

    def self.replace(api_client, workspace_id)
      ApiClient.new(
        environment: api_client.environment,
        id: api_client.id,
        private_key: api_client.pem,
        workspace_id: workspace_id
      )
    end
  end
end
