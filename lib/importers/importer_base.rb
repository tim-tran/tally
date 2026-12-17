# frozen_string_literal: true

# Base class for all importers. Each importer should inherit from this class and implement the `import` method.
class Importers::ImporterBase
  attr_reader :file_name, :errors

  def initialize(content:, file_name:)
    @content = content
    @file_name = file_name
    @errors = []
  end

  # Import the content. This method should be implemented by subclasses.
  # Must return true if the import was successful, or false if there were errors.
  def import!
    raise NotImplementedError, "Subclasses must implement the `import!` method"
  end
end
