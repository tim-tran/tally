require "test_helper"

class HealthCheckTest < ActionDispatch::IntegrationTest
  # One test replaces the database connection, which would break the transaction
  # that each test normally runs in.
  self.use_transactional_tests = false

  test "the health check responds when the database answers" do
    get health_check_path

    assert_response :success
  end

  test "the health check fails when the database cannot be reached" do
    with_unreachable_database do
      get health_check_path
    end

    assert_response :internal_server_error
  end

  private
    def with_unreachable_database
      original = ActiveRecord::Base.connection_db_config
      # Nothing listens on port 1, so every connection is refused at once.
      ActiveRecord::Base.establish_connection(original.configuration_hash.merge(port: 1))
      yield
    ensure
      ActiveRecord::Base.establish_connection(original)
    end
end
