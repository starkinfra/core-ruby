# frozen_string_literal: true

module StarkCore
  module Utils
    module Cache
      @starkbank_public_key = nil
      class << self; attr_accessor :starkbank_public_key; end
      @starkbank_public_keys = nil
      class << self; attr_accessor :starkbank_public_keys; end
    end
  end
end
