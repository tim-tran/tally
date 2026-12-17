class CreateImports < ActiveRecord::Migration[8.1]
  def change
    create_table :imports do |t|
      t.string :kind, null: false
      t.string :file_name, null: false
      t.integer :row_count, null: false
      # An import is never changed after it is saved, so it has no updated_at.
      t.datetime :created_at, null: false
    end
  end
end
