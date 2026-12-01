# frozen_string_literal: true

require "test_helper"
require_relative "../support/middleware_setup"
require_relative "../support/dummy_jobs"

module Sidekiq
  class TestRedisPush < Minitest::Test
    include MiddlewareSetup

    QUEUE = "corral_redis_push_test"

    def setup
      install_middleware
    end

    def teardown
      clear_queue if @redis_available
      uninstall_middleware
    end

    def test_push_through_redis_lands_in_corral_queue
      Sidekiq::Testing.disable! do
        require_redis
        clear_queue
        DummyJob.set(corral: QUEUE.to_sym).perform_async
        jobs = queued_jobs

        assert_equal(1, jobs.size)
        assert_equal(QUEUE, jobs.first["queue"])
        assert_equal(QUEUE, jobs.first["corral"])
      end
    end

    private

    def require_redis
      Sidekiq.redis(&:ping)
      @redis_available = true
    rescue StandardError => e
      flunk("Redis is required in CI: #{e.class}") if ENV["CI"]
      skip("Redis is not available: #{e.class}")
    end

    def queued_jobs
      payloads = Sidekiq.redis { |conn| conn.lrange("queue:#{QUEUE}", 0, -1) }
      payloads.map { |payload| Sidekiq.load_json(payload) }
    end

    def clear_queue
      Sidekiq.redis do |conn|
        conn.del("queue:#{QUEUE}")
        conn.srem("queues", [QUEUE])
      end
    end
  end
end
