require "rails_helper"

RSpec.describe "Health check", type: :request do
  # One example replaces the database connection, which would break the transaction
  # that each example normally runs in.
  self.use_transactional_tests = false

  it "responds when the database answers" do
    get health_check_path

    expect(response).to have_http_status(:ok)
  end

  it "fails when the database cannot be reached" do
    with_unreachable_database do
      get health_check_path
    end

    expect(response).to have_http_status(:internal_server_error)
  end

  def with_unreachable_database
    original = ActiveRecord::Base.connection_db_config
    # Nothing listens on port 1, so every connection is refused at once.
    ActiveRecord::Base.establish_connection(original.configuration_hash.merge(port: 1))
    yield
  ensure
    ActiveRecord::Base.establish_connection(original)
  end
end
