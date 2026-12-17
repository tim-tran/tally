# frozen_string_literal: true

# What every kind of importer has in common. Subclasses implement import!.
class Importers::ImporterBase
  attr_reader :file_name, :errors, :import

  def initialize(content:, file_name:)
    # Files are UTF-8. Text read as binary is relabelled, so bad bytes are reported, not saved.
    @content = content.dup.force_encoding(Encoding::UTF_8)
    @file_name = file_name
    @errors = []
    @import = nil
  end

  # Saves the import and its records and returns true, or saves nothing, fills errors
  # and returns false.
  def import!
    raise NotImplementedError, "Subclasses must implement the `import!` method"
  end
end
