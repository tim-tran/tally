# frozen_string_literal: true

# Turns the text of an imported file into an Import and its records.
module Importers
  # The one way in. Runs the importer for the kind and returns it: afterwards it holds
  # either the saved import or the errors, in which case nothing was saved.
  def self.import(kind:, content:, file_name:)
    importer_class = case kind
    when "orders" then OrdersImporter
    else raise ArgumentError, "Unknown kind of import: #{kind.inspect}"
    end

    importer_class.new(content: content, file_name: file_name).tap(&:import!)
  end
end
