# typed: strict
# frozen_string_literal: true

module Spoom
  module RBS
    class Comments
      #: Array[Annotation]
      attr_reader :annotations

      #: Array[Signature]
      attr_reader :signatures

      #: -> void
      def initialize
        @annotations = [] #: Array[Annotation]
        @signatures = [] #: Array[Signature]
      end

      #: -> bool
      def empty?
        @annotations.empty? && @signatures.empty?
      end

      #: -> Array[Annotation]
      def class_annotations
        @annotations.select do |annotation|
          case annotation.string
          when "@abstract", "@interface", "@sealed", "@final"
            true
          when /^@requires_ancestor: /
            true
          else
            false
          end
        end
      end

      #: -> Array[Annotation]
      def method_annotations
        @annotations.select do |annotation|
          case annotation.string
          when "@abstract",
               "@final",
               "@override",
               "@override(allow_incompatible: true)",
               "@override(allow_incompatible: :visibility)",
               "@overridable",
               "@without_runtime"
            true
          else
            false
          end
        end
      end
    end

    class Comment
      #: String
      attr_reader :string

      #: Prism::Location
      attr_reader :location

      #: (String, Prism::Location) -> void
      def initialize(string, location)
        @string = string
        @location = location
      end

      # The `#` comments written inside this RBS comment (e.g.: #| String, # this is the inner comment)
      #
      # The RBS parser discards them, so they are found by lexing the RBS, which unlike looking for `#` doesn't
      # mistake one written inside a string literal type (e.g. `"#"`) for a comment.
      #
      #: -> Array[String]
      def inner_comments
        return [] unless @string.include?("#")

        ::RBS::Parser.lex(@string).value.filter_map do |token|
          token.location.source if token.type == :tCOMMENT || token.type == :tLINECOMMENT
        end
      end
    end

    class Annotation < Comment
      #: () -> bool
      def abstract?
        @string == "@abstract"
      end
    end

    class Signature < Comment
      # Locations of the `#|` continuation comment lines that make up a multiline signature,
      # in addition to the `#:` line tracked by `location`.
      #: Array[Prism::Location]
      attr_reader :continuation_locations

      #: (String, Prism::Location, ?continuation_locations: Array[Prism::Location]) -> void
      def initialize(string, location, continuation_locations: [])
        super(string, location)
        @continuation_locations = continuation_locations
      end
    end

    class TypeAlias < Comment; end

    # @requires_ancestor: Spoom::Visitor
    module ExtractRBSComments
      #: (Prism::Node) -> Comments
      def node_rbs_comments(node)
        res = Comments.new

        comments = leading_comments(node).reverse
        return res if comments.empty?

        continuation_comments = [] #: Array[Prism::Comment]

        last_line = node.location.start_line

        comments.each do |comment|
          string = comment.slice

          comment_line = comment.location.end_line

          break if comment_line < last_line - 1

          last_line = comment_line

          if string.start_with?("# @")
            string = string.delete_prefix("#").strip
            res.annotations << Annotation.new(string, comment.location)
          elsif string.start_with?("#: ")
            string = string.delete_prefix("#:").strip
            location = comment.location
            continuation_locations = [] #: Array[Prism::Location]

            continuation_comments.reverse_each do |continuation_comment|
              string = "#{string}\n#{continuation_comment.slice.delete_prefix("#|")}"
              location = location.join(continuation_comment.location)
              continuation_locations << continuation_comment.location
            end
            continuation_comments.clear

            next if string.start_with?("type ")

            res.signatures.prepend(Signature.new(string, location, continuation_locations:))
          elsif string.start_with?("#|")
            continuation_comments << comment
          end
        end

        res
      end
    end
  end
end
