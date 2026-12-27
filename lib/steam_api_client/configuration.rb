# frozen_string_literal: true

module SteamApiClient
  # Global defaults for every Client, set with `SteamApiClient::Client.configure`.
  # Values given to Client.new override them.
  class Configuration
    DEFAULT_TIMEOUT = 10
    DEFAULT_CONNECT_TIMEOUT = 5
    DEFAULT_ADAPTER = :net_http
    DEFAULT_RETRIES = 0
    DEFAULT_MAX_RETRY_WAIT = 30
    MAX_RETRIES = 10

    # Steam Web API token, sent on the endpoints that need one
    attr_accessor :api_token
    # How long to wait for Steam's answer, in seconds. With :net_http this limits each read,
    # not the whole request: an answer that arrives slowly, in pieces, can take longer.
    attr_accessor :timeout
    # Maximum time, in seconds, to establish the connection
    attr_accessor :connect_timeout
    # Faraday adapter used for the requests, e.g. :net_http (default) or any
    # adapter gem the app installs
    attr_accessor :adapter
    # How many times to retry a request Steam answers with 429, 502, 503 or 504:
    # an Integer from 0 to MAX_RETRIES (0, the default, never retries)
    attr_reader :retries
    # The longest wait, in seconds, before a retry, jitter included. Each retry waits
    # Retry-After, or 1s, 2s, 4s... plus up to 0.5s of random jitter, capped so the
    # total never exceeds this. A Retry-After that doesn't fit is not waited: the
    # error is raised at once.
    attr_reader :max_retry_wait

    def initialize
      @api_token = nil
      @timeout = DEFAULT_TIMEOUT
      @connect_timeout = DEFAULT_CONNECT_TIMEOUT
      @adapter = DEFAULT_ADAPTER
      @retries = DEFAULT_RETRIES
      @max_retry_wait = DEFAULT_MAX_RETRY_WAIT
      @connection = nil
    end

    # Sets how many times to retry a 429, 502, 503 or 504 answer
    # @param [Integer] retries an Integer from 0 to MAX_RETRIES
    # @raise [ArgumentError] if retries isn't an Integer from 0 to MAX_RETRIES
    # @return [Integer] the given retries
    def retries=(retries)
      @retries = self.class.validate_retries!(retries)
    end

    # Sets the longest wait, in seconds, before a retry (jitter included)
    # @param [Numeric] max_retry_wait a number of seconds of 0 or more
    # @raise [ArgumentError] if max_retry_wait isn't a number of seconds of 0 or more
    # @return [Numeric] the given max_retry_wait
    def max_retry_wait=(max_retry_wait)
      @max_retry_wait = self.class.validate_max_retry_wait!(max_retry_wait)
    end

    # Checks a retries setting
    # @param [Object] retries the value to check
    # @raise [ArgumentError] if it isn't an Integer from 0 to MAX_RETRIES
    # @return [Integer] the given retries
    def self.validate_retries!(retries)
      return retries if retries.is_a?(Integer) && (0..MAX_RETRIES).cover?(retries)

      raise ArgumentError, "retries must be an Integer between 0 and #{MAX_RETRIES}, got #{retries.inspect}"
    end

    # Checks a max_retry_wait setting
    # @param [Object] max_retry_wait the value to check
    # @raise [ArgumentError] if it isn't a number of seconds of 0 or more
    # @return [Numeric] the given max_retry_wait
    def self.validate_max_retry_wait!(max_retry_wait)
      return max_retry_wait if max_retry_wait.is_a?(Numeric) && max_retry_wait >= 0

      raise ArgumentError, "max_retry_wait must be a number of seconds of 0 or more, got #{max_retry_wait.inspect}"
    end

    # Customizes the Faraday connection of every client (middleware, adapter
    # options...). It runs after the adapter is set, so it can replace it.
    # Without a block, only returns the one already set.
    # @example
    #   config.connection { |faraday| faraday.proxy = "http://localhost:8080" }
    # @yieldparam [Faraday::Connection] faraday
    # @return [Proc, nil] the block, nil when none is set
    def connection(&block)
      block ? @connection = block : @connection
    end

    # Tells whether a usable API token is configured
    # @return [Boolean]
    def token?
      !api_token.to_s.empty?
    end

    # @return [Hash{Symbol => Object}] the settings, with the token redacted. The connection block is left out.
    def to_h
      {
        api_token: token? ? "[REDACTED]" : nil, timeout: timeout, connect_timeout: connect_timeout, adapter: adapter,
        retries: retries, max_retry_wait: max_retry_wait
      }
    end

    # Keeps the token out of logs, consoles and error trackers
    # @return [String]
    def inspect
      self.class.inspect_settings(self)
    end

    # The settings of a Configuration or a Client, with the token redacted
    # @param [SteamApiClient::Configuration, SteamApiClient::Client] object
    # @return [String]
    def self.inspect_settings(object)
      token = object.api_token.to_s.empty? ? "nil" : "[REDACTED]"
      settings = "timeout=#{object.timeout} connect_timeout=#{object.connect_timeout} adapter=#{object.adapter.inspect} " \
        "retries=#{object.retries} max_retry_wait=#{object.max_retry_wait}"
      "#<#{object.class.name} api_token=#{token} #{settings}>"
    end
  end
end
