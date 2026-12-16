# Deployments and bin/smoke ask this whether Tally works: 200 if the app can query
# its database, 500 if not. Like Rails' own health check, it skips ApplicationController,
# so that nothing added there can make it fail.
class HealthController < ActionController::Base
  def show
    ActiveRecord::Base.with_connection { |connection| connection.select_value("SELECT 1") }
    head :ok
  rescue ActiveRecord::ActiveRecordError => error
    # Only database errors. Anything else is a bug and should show up as one.
    logger.error "Health check failed: #{error.class}: #{error.message}"
    head :internal_server_error
  end
end
