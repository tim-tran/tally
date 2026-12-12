require "test_helper"

class HomePageTest < ActionDispatch::IntegrationTest
  test "the home page introduces Tally" do
    get root_path

    assert_response :success
    assert_select "title", "Tally"
    assert_select "h1", "Tally"
  end

  test "the health check responds" do
    get rails_health_check_path

    assert_response :success
  end
end
