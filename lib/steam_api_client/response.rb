# frozen_string_literal: true

require "forwardable"

module SteamApiClient
  # Steam's answer to a request
  class Response
    extend Forwardable

    # Marks a body that hasn't been parsed yet, since a parsed body can be nil
    NOT_PARSED = Object.new.freeze
    private_constant :NOT_PARSED

    # @!method success?
    #   @return [Boolean] whether the status is 2xx
    # @!method body
    #   @return [String, Hash, Array] the body, already parsed when the connection has Faraday's :json middleware
    # @!method headers
    #   @return [Faraday::Utils::Headers] the HTTP headers, whose names ignore case
    def_delegators :@raw_response, :success?, :body, :headers
    # @return [SteamApiClient::Request] the request answered
    attr_accessor :request

    # @param [Faraday::Response] raw_response
    # @param [SteamApiClient::Endpoint] endpoint the endpoint called, which builds the result
    # @param [SteamApiClient::Request] request the request answered
    def initialize(raw_response:, endpoint:, request:)
      @raw_response = raw_response
      @endpoint = endpoint
      @request = request
      @parsed_body = NOT_PARSED
    end

    # @return [Boolean] whether the status isn't 2xx
    def fail?
      !success?
    end

    # @return [Integer] the HTTP status code
    def status_code
      raw_response.status
    end

    # The body's JSON object, with symbol keys. Always a Hash: it's empty when the body
    # isn't JSON, or is JSON but not an object (e.g. a list). #json raises instead.
    # The body is parsed once; repeated calls return the same Hash, so don't mutate it.
    # @return [Hash]
    def to_h
      json = parse_body
      json.is_a?(Hash) ? json : {}
    rescue JSON::ParserError
      {}
    end

    # Steam's JSON, untouched (keys symbolized). The body is parsed once; repeated calls
    # return the same Hash as #to_h, so don't mutate it.
    # @return [Hash]
    # @raise [SteamApiClient::Errors::ResponseParseError] if the body isn't a JSON object
    def json
      parse_body.tap do |json|
        raise Model::Error, "expected a JSON object, got #{json.class}" unless json.is_a?(Hash)
      end
    rescue Model::Error
      raise Errors::ResponseParseError.new(self, endpoint)
    rescue JSON::ParserError => error
      raise Errors::ResponseParseError.new(self, endpoint), cause: safe_parser_error(error)
    end

    # The endpoint's result, built from the JSON body
    # @return [Data, Array, Integer, nil] see SteamApiClient::Endpoints
    # @raise [SteamApiClient::Errors::ResponseParseError] if the body isn't a JSON object
    #   or doesn't match the endpoint's result
    def result
      endpoint.result(json)
    rescue Model::Error
      raise Errors::ResponseParseError.new(self, endpoint)
    end

    # Shows the status and the request, with the API token redacted
    # @return [String]
    def inspect
      "#<#{self.class.name} status=#{status_code} request=#{request.inspect}>"
    end

    private

    attr_accessor :raw_response, :endpoint

    # json 3 rejects duplicate keys by default; keep json 2's behavior (last one wins)
    # so a response parses the same whichever json version the app uses.
    # Faraday's :json middleware leaves a Hash or Array in the body; accept it
    # instead of parsing its Ruby inspect string. Only a successful parse is cached,
    # so a bad body raises again on the next call.
    def parse_body
      return @parsed_body unless @parsed_body.equal?(NOT_PARSED)

      body = raw_response.body
      parsed = (body.is_a?(Hash) || body.is_a?(Array)) ? symbolize_json(body) : ::JSON.parse(body.to_s, symbolize_names: true, allow_duplicate_key: true)
      @parsed_body = parsed
    end

    # The parser's message quotes part of the body, how much depends on the json version,
    # so it can show only a piece of the token. Hidden whenever the body has the token.
    def safe_parser_error(error)
      text = body.to_s.dup.force_encoding(Encoding::UTF_8).scrub("?")
      return error unless request.is_a?(Request) && request.redact(text) != text

      error.class.new("invalid JSON (details hidden: the body shows the API token)").tap do |copy|
        copy.set_backtrace(error.backtrace)
      end
    end

    def symbolize_json(value)
      ::JSON.parse(::JSON.generate(value), symbolize_names: true, allow_duplicate_key: true)
    end
  end
end
