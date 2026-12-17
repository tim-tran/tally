# frozen_string_literal: true

# Imports the shop's orders file: order_id, date, customer, description, amount.
class Importers::OrdersImporter < Importers::ImporterBase
  HEADER = %w[order_id date customer description amount].freeze
  DATE_FORMAT = /\A(\d{4})-(\d{2})-(\d{2})\z/
  # Dollars, with no separators or symbol, and at most two decimal places. A minus sign
  # is let through only so that a negative amount gets its own reason.
  AMOUNT_FORMAT = /\A-?\d+(?:\.\d{1,2})?\z/
  # The largest value of the amount_cents integer column, and the same amount in dollars.
  MAX_CENTS = 2**31 - 1
  MAX_AMOUNT = (BigDecimal(MAX_CENTS) / 100).to_s("F")

  def import!
    csv = CSV.new(@content, headers: true)
    begin
      rows = numbered_rows(csv)
    rescue CSV::MalformedCSVError => error
      # Includes text that is not UTF-8. The rest of the file can't be read, so this is the only error.
      reason = error.message.delete_suffix(" in line #{error.line_number}.")
      @errors = [ line_error(error.line_number, "the line is not valid CSV: #{reason}") ]
      return false
    end
    @errors = file_errors(csv.headers, rows)
    return false if @errors.any?

    orders = rows.map do |line, row|
      reasons = []
      attributes = order_attributes(row, reasons)
      @errors.concat(reasons.map { |reason| line_error(line, reason) })
      attributes
    end
    return false if @errors.any?

    ActiveRecord::Base.transaction do
      @import = Import.create!(kind: "orders", file_name: file_name, row_count: orders.size)
      orders.each { |attributes| @import.orders.create!(attributes) }
    end
    true
  end

  private
    def line_error(line, reason)
      "line #{line}: #{reason}"
    end

    # Each row with its line number, counting the header as line 1. Rows whose fields are
    # all empty, such as blank lines, are skipped. skip_blanks would renumber the lines.
    def numbered_rows(csv)
      csv.each_with_object([]) do |row, rows|
        rows << [ csv.lineno, row ] unless row.fields.all?(&:blank?)
      end
    end

    # A file that is empty or of the wrong kind is reported before any row is checked.
    def file_errors(headers, rows)
      if @content.blank?
        [ line_error(1, "the file is empty") ]
      elsif headers != HEADER
        [ line_error(1, "the header must be #{HEADER.join(",").inspect}, not #{headers.join(",").inspect}") ]
      elsif rows.empty?
        [ line_error(2, "the file has no orders") ]
      else
        []
      end
    end

    # The attributes of an order made from the row. Adds the reason for each problem with
    # the row to reasons, in the order of the columns.
    def order_attributes(row, reasons)
      if row.size > HEADER.size
        # Usually a comma that should have been quoted, which moves every later field.
        reasons << "the row has #{row.size} fields, not #{HEADER.size}"
        return
      end

      HEADER.each_with_object({}) do |field, attributes|
        value = row[field]
        if value.blank?
          reasons << "#{field} is missing"
        elsif field == "date"
          attributes[:date] = parse_date(value, reasons)
        elsif field == "amount"
          attributes[:amount_cents] = parse_amount(value, reasons)
        else
          attributes[field.to_sym] = value
        end
      end
    end

    # Date.parse and Date.strptime both accept other forms, such as 01/06/2026 or 2026-6-1.
    def parse_date(text, reasons)
      parts = text.match(DATE_FORMAT)&.captures&.map(&:to_i)
      if parts && Date.valid_date?(*parts)
        Date.new(*parts)
      else
        reasons << "date #{text.inspect} must be a real date in YYYY-MM-DD form"
        nil
      end
    end

    # The amount in whole cents.
    def parse_amount(text, reasons)
      unless text.match?(AMOUNT_FORMAT)
        reasons << "amount #{text.inspect} must be a number with at most two decimal places, such as 12.50"
        return
      end

      # BigDecimal keeps the exact digits. A float would turn 0.29 into 28 cents.
      cents = (BigDecimal(text) * 100).to_i
      return cents if cents.between?(0, MAX_CENTS)

      reasons << if cents.negative?
        "amount #{text.inspect} must not be negative"
      else
        "amount #{text.inspect} must be at most #{MAX_AMOUNT}"
      end
      nil
    end
end
