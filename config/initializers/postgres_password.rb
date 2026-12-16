# Without a password, the app would start and then fail every request that reads a record.
# Refuse to start instead, like config/initializers/secret_key_base.rb.
#
# The image build sets SECRET_KEY_BASE_DUMMY and has no database, so skip the check there.
if Rails.env.production? && !ENV["SECRET_KEY_BASE_DUMMY"] && ENV["POSTGRES_PASSWORD"].blank?
  abort "Tally cannot start: POSTGRES_PASSWORD is missing or empty. Set it when starting the app."
end
