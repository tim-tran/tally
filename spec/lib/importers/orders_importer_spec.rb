require "rails_helper"

RSpec.describe Importers::OrdersImporter do
  let(:header) { "order_id,date,customer,description,amount\n" }

  it "imports multiple orders" do
    csv = header + <<~CSV
      ORD-001,2024-06-01,John Doe,Red potion,0.29
      ORD-002,2024-06-02,Jane Doe,Blue potion,100.05
      ORD-003,2024-06-03,John Crow,Invisibility potion,12345.67
    CSV

    importer = Importers::OrdersImporter.new(content: csv, file_name: "orders.csv")
    result = nil
    expect { result = importer.import! }
      .to change(Order, :count).by(3)
      .and change(Import, :count).by(1)
    expect(result).to be true

    import = Import.last
    expect(import).to have_attributes(
      kind: "orders",
      file_name: "orders.csv",
      row_count: 3
    )

    order = Order.find_by(order_id: "ORD-001")
    expect(order).to have_attributes(
      import: import,
      date: Date.parse("2024-06-01"),
      customer: "John Doe",
      description: "Red potion",
      amount_cents: 29
    )
    order = Order.find_by(order_id: "ORD-002")
    expect(order).to have_attributes(
      import: import,
      date: Date.parse("2024-06-02"),
      customer: "Jane Doe",
      description: "Blue potion",
      amount_cents: 10005
    )
    order = Order.find_by(order_id: "ORD-003")
    expect(order).to have_attributes(
      import: import,
      date: Date.parse("2024-06-03"),
      customer: "John Crow",
      description: "Invisibility potion",
      amount_cents: 1234567
    )

    expect(importer.errors).to be_empty
  end

  it 'handles ignores empty lines in the CSV' do
    csv = header + <<~CSV

      ORD-001,2024-06-01,John Doe,Red potion,0.29
    CSV

    importer = Importers::OrdersImporter.new(content: csv, file_name: "orders.csv")
    result = nil
    expect { result = importer.import! }
      .to change(Order, :count).by(1)
      .and change(Import, :count).by(1)
    expect(result).to be true

    import = Import.last
    expect(import).to have_attributes(
      kind: "orders",
      file_name: "orders.csv",
      row_count: 1
    )
    order = Order.find_by(order_id: "ORD-001")
    expect(order).to have_attributes(
      import: import,
      date: Date.parse("2024-06-01"),
      customer: "John Doe",
      description: "Red potion",
      amount_cents: 29
    )
    expect(importer.errors).to be_empty
  end

  it 'saves nothing on error and lists errors' do
    csv = header + <<~CSV
      ORD-001,not a date,John Doe,Red potion,0.29
      ORD-002,2024-06-02,Jane Doe,Blue potion,not a number
      ORD-003,2024-06-03,,Invisibility potion,12345.67
    CSV

    importer = Importers::OrdersImporter.new(content: csv, file_name: "orders.csv")
    result = nil
    expect { result = importer.import! }
      .to change(Order, :count).by(0)
      .and change(Import, :count).by(0)
    expect(result).to be false

    expect(importer.errors).to include(/line 2: Invalid date: not a date/)
    expect(importer.errors).to include(/line 3: Invalid amount: 'not a number'/)
    expect(importer.errors).to include(/line 4: Customer can't be blank/)
  end
end
