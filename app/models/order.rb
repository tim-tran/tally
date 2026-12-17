# The shop's own record that a customer bought something.
class Order < ApplicationRecord
  belongs_to :import
end
