# Settings for every spec. Specs that need Rails also require rails_helper.
RSpec.configure do |config|
  config.expect_with :rspec do |expectations|
    expectations.include_chain_clauses_in_custom_matcher_descriptions = true
  end

  config.mock_with :rspec do |mocks|
    mocks.verify_partial_doubles = true
  end

  config.shared_context_metadata_behavior = :apply_to_host_groups

  # Run only the examples tagged :focus, when there are any.
  config.filter_run_when_matching :focus

  # Run examples in a random order, so they can't depend on each other.
  config.order = :random
  Kernel.srand config.seed
end
