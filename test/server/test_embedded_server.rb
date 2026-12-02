# frozen_string_literal: true

$LOAD_PATH.unshift File.expand_path("../../lib", __dir__)
require "sidekiq/corral"

require "minitest/autorun"
require "minitest/color"

module EmbeddedServer
  LOW = "corral_embedded_low"
  DEFAULT = "corral_embedded_default"
  EXEMPT = "corral_embedded_exempt"
  CORRALS = %w[corral_embedded_family corral_embedded_exempted corral_embedded_symbol].freeze
  QUEUES = [LOW, DEFAULT, EXEMPT, *CORRALS].freeze

  class Recorder
    include Sidekiq::ServerMiddleware

    @events = []
    @lock = Mutex.new

    def self.record(event)
      @lock.synchronize { @events << event }
    end

    def self.events_for(corral)
      @lock.synchronize { @events.select { |event| event[:corral] == corral } }
    end

    def call(_job_instance, job, queue)
      event = {
        class: job["class"],
        queue: queue,
        corral: job["corral"],
        current: Sidekiq::Corral.current,
      }
      Recorder.record(event)
      yield
    end
  end

  class ParentJob
    include Sidekiq::Job

    sidekiq_options queue: LOW.to_sym, retry: false

    def perform
      ChildJob.perform_async
    end
  end

  class ChildJob
    include Sidekiq::Job

    sidekiq_options queue: DEFAULT, retry: false

    def perform
      GrandchildJob.perform_async
    end
  end

  class GrandchildJob
    include Sidekiq::Job

    sidekiq_options queue: DEFAULT, retry: false

    def perform
    end
  end

  class ExemptJob
    include Sidekiq::Job

    sidekiq_options queue: EXEMPT, retry: false

    def perform
      ChildJob.perform_async
    end
  end

  def self.ensure_started
    return if @started

    Sidekiq::Corral.install(exempt_queues: [EXEMPT])
    instance = Sidekiq.configure_embed { |config| configure(config) }
    instance.run
    Minitest.after_run { instance.stop }
    @started = true
  end

  def self.configure(config)
    config.queues = QUEUES.dup
    config[:timeout] = 2
    config.logger.level = Logger::WARN
    config.server_middleware { |chain| chain.add(Recorder) }
  end
end

class TestEmbeddedServer < Minitest::Test
  include EmbeddedServer

  def setup
    skip("Embedded servers need Sidekiq 7+") unless Sidekiq.respond_to?(:configure_embed)
    skip("Set REDIS_URL to run against a real Sidekiq server") unless ENV["REDIS_URL"]
    require_redis
    EmbeddedServer.ensure_started
  end

  def test_parent_child_and_grandchild_run_in_corral
    ParentJob.set(corral: "corral_embedded_family").perform_async
    events = wait_for_events("corral_embedded_family", 3)

    assert_equal(%w[ParentJob ChildJob GrandchildJob], job_names(events))
    assert(events.all? { |event| event[:queue] == "corral_embedded_family" })
    assert(events.all? { |event| event[:current] == "corral_embedded_family" })
  end

  def test_exempt_job_keeps_queue_and_passes_corral_to_children
    ExemptJob.set(corral: "corral_embedded_exempted").perform_async
    events = wait_for_events("corral_embedded_exempted", 3)

    assert_equal(%w[ExemptJob ChildJob GrandchildJob], job_names(events))
    assert_equal(
      [EXEMPT, "corral_embedded_exempted", "corral_embedded_exempted"],
      events.map { |event| event[:queue] },
    )
  end

  def test_symbol_corral_runs_as_string
    ParentJob.set(corral: :corral_embedded_symbol).perform_async
    events = wait_for_events("corral_embedded_symbol", 3)

    assert_equal(%w[ParentJob ChildJob GrandchildJob], job_names(events))
    assert(events.all? { |event| event[:current] == "corral_embedded_symbol" })
  end

  private

  def require_redis
    Sidekiq.redis(&:ping)
  rescue StandardError => e
    flunk("Redis is required in CI: #{e.class}") if ENV["CI"]
    skip("Redis is not available: #{e.class}")
  end

  def wait_for_events(corral, count, timeout: 10)
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + timeout
    loop do
      events = Recorder.events_for(corral)
      return events if events.size >= count
      if Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline
        flunk("Expected #{count} jobs in #{corral}, saw #{events.inspect}")
      end
      sleep(0.05)
    end
  end

  def job_names(events)
    events.map { |event| event[:class].split("::").last }
  end
end
