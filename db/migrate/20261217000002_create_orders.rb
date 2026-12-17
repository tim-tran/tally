class CreateOrders < ActiveRecord::Migration[8.1]
  def change
    create_table :orders do |t|
      t.references :import, null: false, foreign_key: true
      # The shop's own id for the order, kept as the text from the file.
      t.string :order_id, null: false
      t.date :date, null: false
      t.string :customer, null: false
      t.string :description, null: false
      t.integer :amount_cents, null: false
    end
  end
end
