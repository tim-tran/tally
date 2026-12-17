require "rails_helper"

RSpec.describe "Home page", type: :request do
  it "introduces Tally" do
    get root_path

    expect(response).to have_http_status(:ok)
    assert_select "title", "Tally"
    assert_select "h1", "Tally"
    # bin/smoke looks for these words too, so change both together.
    assert_select "p", /Tally matches/
  end
end
