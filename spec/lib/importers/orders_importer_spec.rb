require "rails_helper"

RSpec.describe "Importing an orders file" do
  let(:header) { "order_id,date,customer,description,amount\n" }

  def import(content, file_name: "orders.csv")
    Importers.import(kind: "orders", content: content, file_name: file_name)
  end

  # Rejects the file with exactly these errors, and saves nothing.
  def expect_rejected(content, errors)
    importer = nil
    expect { importer = import(content) }
      .to not_change(Import, :count)
      .and not_change(Order, :count)
    expect(importer.errors).to eq(errors)
    expect(importer.import).to be_nil
  end

  it "saves an import and its orders" do
    csv = header + <<~CSV
      ORD-001,2024-06-01,John Doe,Red potion,0.29
      ORD-002,2024-06-02,Jane Doe,"Blue potion, large",100.05
      ORD-003,2024-06-03,John Crow,Invisibility potion,12345.67
    CSV

    importer = nil
    # Also catches rows saved outside the returned import, such as a second import.
    expect { importer = import(csv) }
      .to change(Order, :count).by(3)
      .and change(Import, :count).by(1)

    expect(importer.errors).to be_empty
    expect(importer.import.reload).to have_attributes(
      kind: "orders",
      file_name: "orders.csv",
      row_count: 3,
      created_at: be_within(1.minute).of(Time.current)
    )
    expect(importer.import.orders.order(:order_id).map { |order|
      [ order.order_id, order.date, order.customer, order.description, order.amount_cents ]
    }).to eq([
      [ "ORD-001", Date.new(2024, 6, 1), "John Doe", "Red potion", 29 ],
      [ "ORD-002", Date.new(2024, 6, 2), "Jane Doe", "Blue potion, large", 100_05 ],
      [ "ORD-003", Date.new(2024, 6, 3), "John Crow", "Invisibility potion", 12345_67 ]
    ])
  end

  it "imports the sample orders file" do
    importer = import(Rails.root.join("samples/orders.csv").read)

    expect(importer.errors).to be_empty
    # The first three have the dates and amounts of charges ch_001 to ch_003 in the processor
    # activity example of #18, which the sample processor file will follow. ord_1004 has no charge.
    expect(importer.import.orders.order(:order_id).pluck(:order_id, :date, :amount_cents)).to eq([
      [ "ord_1001", Date.new(2026, 11, 2), 100_00 ],
      [ "ord_1002", Date.new(2026, 11, 2), 50_00 ],
      [ "ord_1003", Date.new(2026, 11, 3), 80_00 ],
      [ "ord_1004", Date.new(2026, 11, 5), 36_00 ]
    ])
  end

  it "skips empty lines and rows whose fields are all empty" do
    importer = import(header + <<~CSV)

      ORD-001,2024-06-01,John Doe,Red potion,0.29
      ,,,,
    CSV

    expect(importer.errors).to be_empty
    expect(importer.import.row_count).to eq(1)
    expect(importer.import.orders.pluck(:order_id)).to eq([ "ORD-001" ])
  end

  it "rejects an empty file" do
    expect_rejected("", [ "line 1: the file is empty" ])
    expect_rejected("\n\n", [ "line 1: the file is empty" ])
  end

  it "rejects a file with a header and no orders" do
    expect_rejected(header, [ "line 2: the file has no orders" ])
    expect_rejected(header + "\n,,,,\n", [ "line 2: the file has no orders" ])
  end

  it "accepts amounts with up to two decimal places, from zero to the largest the database holds" do
    importer = import(header + <<~CSV)
      ORD-001,2024-06-01,John Doe,Free sample,0
      ORD-002,2024-06-01,John Doe,Free sample,0.00
      ORD-003,2024-06-01,John Doe,Red potion,29
      ORD-004,2024-06-01,John Doe,Red potion,0.5
      ORD-005,2024-06-01,John Doe,Red potion,0.29
      ORD-006,2024-06-01,John Doe,Castle,21474836.47
    CSV

    expect(importer.errors).to be_empty
    expect(importer.import.orders.order(:order_id).pluck(:amount_cents))
      .to eq([ 0, 0, 29_00, 50, 29, 2_147_483_647 ])
  end

  it "rejects amounts that are not numbers with at most two decimal places" do
    expect_rejected(header + <<~CSV, [
      ORD-001,2024-06-01,John Doe,Red potion,abc
      ORD-002,2024-06-01,John Doe,Red potion,1.234
      ORD-003,2024-06-01,John Doe,Red potion,1e3
      ORD-004,2024-06-01,John Doe,Red potion,"1,000.00"
      ORD-005,2024-06-01,John Doe,Red potion,$5.00
      ORD-006,2024-06-01,John Doe,Red potion,.50
      ORD-007,2024-06-01,John Doe,Red potion,5.
      ORD-008,2024-06-01,John Doe,Red potion, 5.00
      ORD-009,2024-06-01,John Doe,Red potion,+5.00
      ORD-010,2024-06-01,John Doe,Red potion,-5.00
      ORD-011,2024-06-01,John Doe,Castle,21474836.48
    CSV
      'line 2: amount "abc" must be a number with at most two decimal places, such as 12.50',
      'line 3: amount "1.234" must be a number with at most two decimal places, such as 12.50',
      'line 4: amount "1e3" must be a number with at most two decimal places, such as 12.50',
      'line 5: amount "1,000.00" must be a number with at most two decimal places, such as 12.50',
      'line 6: amount "$5.00" must be a number with at most two decimal places, such as 12.50',
      'line 7: amount ".50" must be a number with at most two decimal places, such as 12.50',
      'line 8: amount "5." must be a number with at most two decimal places, such as 12.50',
      'line 9: amount " 5.00" must be a number with at most two decimal places, such as 12.50',
      'line 10: amount "+5.00" must be a number with at most two decimal places, such as 12.50',
      'line 11: amount "-5.00" must not be negative',
      'line 12: amount "21474836.48" must be at most 21474836.47'
    ])
  end

  it "accepts a leap day" do
    importer = import(header + "ORD-001,2024-02-29,John Doe,Red potion,0.29\n")

    expect(importer.import.orders.sole.date).to eq(Date.new(2024, 2, 29))
  end

  it "rejects dates that are not real dates in YYYY-MM-DD form" do
    bad_dates = [ "not a date", "01/06/2026", "June 1 2026", "20260601", "2026-6-1",
                  "2026-06-01T00:00", "2026-13-01", "2026-02-30", "2025-02-29" ]
    rows = bad_dates.map { |date| "ORD-001,#{date},John Doe,Red potion,0.29\n" }

    expect_rejected(header + rows.join, bad_dates.each_with_index.map { |date, index|
      "line #{index + 2}: date #{date.inspect} must be a real date in YYYY-MM-DD form"
    })
  end

  it "reports every problem in the file and saves none of its valid orders" do
    expect_rejected(header + <<~CSV, [
      ORD-001,2024-06-01,John Doe,Red potion,0.29
      ORD-002,2024-06-31,,Blue potion,1.234

      ORD-003,2024-06-03,John Crow,Invisibility potion,12345.67
      ORD-004,yesterday,Jane Doe,,-1
    CSV
      'line 3: date "2024-06-31" must be a real date in YYYY-MM-DD form',
      "line 3: customer is missing",
      'line 3: amount "1.234" must be a number with at most two decimal places, such as 12.50',
      'line 6: date "yesterday" must be a real date in YYYY-MM-DD form',
      "line 6: description is missing",
      'line 6: amount "-1" must not be negative'
    ])
  end

  it "rejects a file that is not valid CSV, naming the line where reading stopped" do
    expect_rejected(header + <<~CSV, [ "line 3: the line is not valid CSV: Unclosed quoted field" ])
      ORD-001,2024-06-01,John Doe,Red potion,0.29
      ORD-002,2024-06-02,Jane Doe,"Blue potion,100.05
    CSV
  end

  it "rejects a file that is not UTF-8 text" do
    content = (header + "ORD-001,2024-06-01,Jos\xE9,Red potion,0.29\n").dup.force_encoding("UTF-8")

    expect_rejected(content, [ "line 2: the line is not valid CSV: Invalid byte sequence in UTF-8" ])
    expect_rejected(content.b, [ "line 2: the line is not valid CSV: Invalid byte sequence in UTF-8" ])
  end

  it "refuses a kind it does not know, saving nothing" do
    expect {
      Importers.import(kind: "receipts", content: header, file_name: "orders.csv")
    }.to raise_error(ArgumentError, 'Unknown kind of import: "receipts"')
      .and not_change(Import, :count)
  end

  it "rejects rows with missing fields, naming each one" do
    expect_rejected(header + <<~CSV, [
      ORD-001,2024-06-01,,Red potion,0.29
      ,2024-06-02,Jane Doe,   ,100.05
      ORD-003,2024-06-03

      ORD-004,2024-06-04,John Crow,Invisibility potion,
    CSV
      "line 2: customer is missing",
      "line 3: order_id is missing",
      "line 3: description is missing",
      "line 4: customer is missing",
      "line 4: description is missing",
      "line 4: amount is missing",
      "line 6: amount is missing"
    ])
  end

  it "rejects a row with more fields than the header, without checking its fields" do
    expect_rejected(header + <<~CSV, [ "line 2: the row has 6 fields, not 5" ])
      ORD-001,2024-06-01,John Doe,Red potion, small,not an amount
    CSV
  end

  it "rejects a header that is not exactly the expected columns, without checking the rows" do
    [
      "order_id,date,customer,amount",                      # a missing column
      "order_id,date,customer,description,amount,notes",    # an extra column
      "order_id,customer,date,description,amount",          # columns in another order
      "order_id, date, customer, description, amount",      # spaces after the commas
      "Order_ID,Date,Customer,Description,Amount"           # different capitals
    ].each do |bad_header|
      expect_rejected(bad_header + "\nORD-001,not a date,,,abc\n", [
        "line 1: the header must be \"order_id,date,customer,description,amount\", not \"#{bad_header}\""
      ])
    end
  end
end
