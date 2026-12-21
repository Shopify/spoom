# typed: strict
# frozen_string_literal: true

require "spoom/visitor"

module Spoom
  class ParseError < Error; end

  class << self
    #: (String ruby, file: String) -> [Prism::Node, Array[Prism::Comment]]
    def parse_ruby(ruby, file:)
      result = if Prism::VERSION.to_i >= 2
        Prism.parse(ruby, attach_comments: true)
      else
        Prism.parse(ruby)
      end

      unless result.success?
        message = +"Error while parsing #{file}:\n"
        result.errors.each do |e|
          message << "- #{e.message} (at #{e.location.start_line}:#{e.location.start_column})\n"
        end
        raise ParseError, message
      end

      result.attach_comments! if Prism::VERSION.to_i < 2

      [result.value, result.comments]
    end
  end
end
