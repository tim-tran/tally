# Rails normally looks for the secret key only when a request first needs it, so a
# server without one starts and then fails every request. Look for it at startup instead.
#
# The image build sets SECRET_KEY_BASE_DUMMY because it has no real key. Skip the check
# there, or Rails would write a generated key to tmp/ and it would end up in the image.
unless ENV["SECRET_KEY_BASE_DUMMY"]
  begin
    Rails.application.secret_key_base
  rescue ArgumentError
    abort "Tally cannot start: SECRET_KEY_BASE is missing or empty. Set it when starting the app."
  end
end
