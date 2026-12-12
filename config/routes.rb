Rails.application.routes.draw do
  root "home#show"

  # Returns 200 if the app boots, otherwise 500. Deployments use it to check the new version.
  get "up" => "rails/health#show", as: :rails_health_check
end
