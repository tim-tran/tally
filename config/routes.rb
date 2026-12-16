Rails.application.routes.draw do
  root "home#show"

  # Returns 200 if the app can query its database, otherwise 500. Deployments use it to check the new version.
  get "up" => "health#show", as: :health_check
end
