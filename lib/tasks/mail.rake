namespace :seos do
  namespace :mail do
    desc "Show authentication mail and Solid Queue activity without exposing job arguments"
    task status: :environment do
      puts "Devise — envoi activé = #{Devise::Mailer.perform_deliveries}, méthode = #{Devise::Mailer.delivery_method}"
      puts "Active Job — #{AuthenticationEmailJob.queue_adapter.class.name}"
      next unless AuthenticationEmailJob.queue_adapter.is_a?(ActiveJob::QueueAdapters::SolidQueueAdapter)

      processes = SolidQueue::Process.where(last_heartbeat_at: 2.minutes.ago..).group(:kind).count
      queue = SolidQueue::Queue.new(AuthenticationEmailJob.new.queue_name)
      puts "Solid Queue — workers = #{processes.fetch('Worker', 0)}, dispatchers = #{processes.fetch('Dispatcher', 0)}, file #{queue.name} en pause = #{queue.paused?}"

      jobs = SolidQueue::Job.where(class_name: "AuthenticationEmailJob", finished_at: nil)
      ready = jobs.joins(:ready_execution)
      failed = SolidQueue::FailedExecution.where(job_id: jobs.select(:id))
      puts "Authentification — en attente = #{ready.count}, en cours = #{jobs.joins(:claimed_execution).count}, planifiés = #{jobs.joins(:scheduled_execution).count}, en échec = #{failed.count}"
      if (oldest = ready.minimum(:created_at))
        puts "Plus ancien en attente — #{oldest.iso8601}"
      end
      if (last = failed.order(created_at: :desc).first)
        puts "Dernier échec — #{last.created_at.iso8601} — #{last.exception_class}"
      end
      deliveries = MailDelivery.where("message_id LIKE ?", "auth-%").where(created_at: 24.hours.ago..).group(:status).count
      puts "Gmail sur 24 h — acceptés = #{deliveries.fetch('sent', 0)}, incertains = #{deliveries.fetch('uncertain', 0)}"
    end

    desc "Check queue activity and Gmail SMTP without sending mail or displaying secrets"
    task check: :status do
      SeosMail::Gmail.new.check_authorization!
      puts "Gmail SMTP : authentification réussie. Aucun e-mail envoyé."
    rescue SeosMail::Gmail::ConfigurationError, SeosMail::Gmail::SendRejected, SeosMail::Gmail::TemporaryError => error
      abort "Gmail SMTP : #{error.message}"
    end
  end
end
