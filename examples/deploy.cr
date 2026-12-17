require "../src/faceplate"

# Run it:
#   crystal run examples/deploy.cr -- app build --prod payments
#   crystal run examples/deploy.cr -- app push --staging --tag=2026.01 payments
#   crystal run examples/deploy.cr -- app rollback --prod payments --to=2025.12
#   crystal run examples/deploy.cr -- infra status --prod
#   crystal run examples/deploy.cr -- infra apply --staging --dry-run
#   crystal run examples/deploy.cr -- --help
macro target_env
  group :env, require: :exactly_one do
    flag prod, description: "Production environment"
    flag staging, description: "Staging environment"
    flag local, description: "Local development environment"
  end
end

APPS = %w[payments billing checkout inventory notifications]

module Deploy
  module App
    class Build < Faceplate::Command
      description "Build a deployable artifact for an app"
      target_env

      argument app : String do
        description "App name"
        completion { |cur| APPS.select(&.starts_with?(cur)) }
      end

      flag dry_run, short: "n", description: "Plan without executing"

      before do
        stderr.puts "[#{env_label}] building #{app}..."
      end

      after do
        stderr.puts "[#{env_label}] build of #{app} complete"
      end

      def call : Int32?
        if dry_run?
          stdout.puts "(dry-run) would build #{app} for #{env_label}"
        else
          stdout.puts "built #{app}@#{Time.utc.to_unix} for #{env_label}"
        end
        0
      end

      private def env_label
        prod? ? "prod" : staging? ? "staging" : "local"
      end
    end

    class Push < Faceplate::Command
      description "Push the built artifact to its registry"
      target_env

      argument app : String do
        completion { |cur| APPS.select(&.starts_with?(cur)) }
      end

      option tag : String, description: "Tag to push (e.g. 2026.01)"

      def call : Int32?
        stdout.puts "pushed #{app}:#{tag} to #{prod? ? "prod" : staging? ? "staging" : "local"} registry"
        0
      end
    end

    class Rollback < Faceplate::Command
      description "Roll back a deployed app to a previous version"
      target_env

      argument app : String do
        completion { |cur| APPS.select(&.starts_with?(cur)) }
      end

      option to : String?, description: "Version to roll back to (e.g. 2025.12)"
      option commit_ish : String?, description: "Git commit to roll back to",
        requires: "to"

      def call : Int32?
        stdout.puts "rolling back #{app} on #{prod? ? "prod" : staging? ? "staging" : "local"} to #{to || "previous"}"
        stdout.puts "  (pinned commit: #{commit_ish})" if commit_ish
        0
      end
    end

    class Root < Faceplate::Command
      name "app"
      description "App-level deployment operations"
      subcommand Build
      subcommand Push
      subcommand Rollback
    end
  end

  module Infra
    class Status < Faceplate::Command
      description "Show infrastructure status"
      target_env

      def call : Int32?
        stdout.puts "infrastructure on #{prod? ? "prod" : staging? ? "staging" : "local"}: healthy"
        0
      end
    end

    class Apply < Faceplate::Command
      description "Apply infrastructure changes"
      target_env
      flag dry_run, short: "n", description: "Plan changes without applying"

      def call : Int32?
        env = prod? ? "prod" : staging? ? "staging" : "local"
        if dry_run?
          stdout.puts "(dry-run) would apply infra changes to #{env}"
        else
          stdout.puts "applied infra changes to #{env}"
        end
        0
      end
    end

    class Root < Faceplate::Command
      name "infra"
      description "Infrastructure-level operations"
      subcommand Status
      subcommand Apply
    end
  end

  class CLI < Faceplate::Command
    name "deploy"
    description "Deploy applications and infrastructure"
    version "1.0.0"

    builtin_completion
    builtin_man

    subcommand App::Root, group: "Applications"
    subcommand Infra::Root, group: "Infrastructure"
  end
end

Deploy::CLI.run
