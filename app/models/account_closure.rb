class AccountClosure < ApplicationRecord
  belongs_to :user
  scope :pending, -> { where(cancelled_at: nil, completed_at: nil) }
  scope :due, -> { pending.where("erase_at <= ?", Time.current) }
  validates :requested_at, :erase_at, presence: true

  def pending? = cancelled_at.nil? && completed_at.nil?
  def recoverable? = pending? && erase_at > Time.current && !user.anonymized?
end
