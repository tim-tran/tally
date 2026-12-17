# The shop's own record that a customer bought something.
class Order < ApplicationRecord
  belongs_to :import

  validates :order_id, :date, :customer, :description, :amount_cents, presence: true
end
