# frozen_string_literal: true

class Importers::OrdersImporter < Importers::ImporterBase
  def import!
    Import.transaction do
      import = Import.create!(kind: :orders, file_name: @file_name, row_count: 0)

      line_number = 1
      CSV.parse(@content, headers: true) do |row|
        line_number = line_number + 1
        next if row.to_h.values.join.blank? # Skip empty lines

        unless valid_amount?(row["amount"])
          @errors << "line #{line_number}: Invalid amount: '#{row["amount"]}'"
          next
        end
        cents_amount = (BigDecimal(row["amount"]) * 100).to_i

        begin
          Order.create!(
            import: import,
            order_id: row["order_id"],
            date: Date.parse(row["date"]),
            customer: row["customer"],
            description: row["description"],
            # Use BigDecimal to avoid floating-point precision issues when converting to cents
            amount_cents: cents_amount
          )
        rescue ActiveRecord::RecordInvalid => e
          @errors << "line #{line_number}: #{e.record.errors.full_messages.join(', ')}"
        rescue Date::Error => e
          @errors << "line #{line_number}: Invalid date: #{row["date"]}"
        rescue ArgumentError => e
          @errors << "line #{line_number}: #{e.message}"
        end
      end

      raise ActiveRecord::Rollback unless @errors.empty?

      import.update!(row_count: import.orders.count)
    end
    @errors.empty?
  end

  def valid_amount?(str)
    !Float(str, exception: false).nil?
  end
end
