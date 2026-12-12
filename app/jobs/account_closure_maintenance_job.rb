class AccountClosureMaintenanceJob < ApplicationJob
  def perform
    AccountClosure.due.find_each { |closure| AccountErasureJob.perform_later(closure.id) }
  end
end
