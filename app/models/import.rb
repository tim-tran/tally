# One file of records added to Tally at one time.
class Import < ApplicationRecord
  enum :kind, { orders: "orders" }, validate: true

  has_many :orders, dependent: :restrict_with_exception
end
