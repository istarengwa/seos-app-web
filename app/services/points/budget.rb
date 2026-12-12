module Points
  class Budget
    STEP = 10
    MAXIMUM = 999_990

    def self.valid_amount?(amount) = amount.is_a?(Integer) && (STEP..MAXIMUM).cover?(amount) && (amount % STEP).zero?
    def self.balance(user_id) = PointAccount.where(user_id: user_id, kind: "user").pick(:balance) || 0

    def self.require!(user_id, amount)
      raise Exchanges::Invalid, "Solde Points Services insuffisant pour cet engagement (#{amount} PS nécessaires)." unless amount.is_a?(Integer) && amount.positive? && balance(user_id) >= amount
    end
  end
end
