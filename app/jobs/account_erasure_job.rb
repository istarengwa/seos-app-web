class AccountErasureJob < ApplicationJob
  retry_on StandardError, wait: :polynomially_longer, attempts: 10

  def perform(closure_id)
    closure = AccountClosure.find_by(id: closure_id)
    Accounts::Closure.erase!(closure: closure) if closure
  end
end
