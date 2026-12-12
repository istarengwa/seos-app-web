class CreateAccountClosures < ActiveRecord::Migration[8.1]
  def change
    remove_check_constraint :users, name: "users_status", expression: "status IN ('pending', 'active', 'suspended', 'anonymized')"
    add_check_constraint :users, "status IN ('pending', 'active', 'suspended', 'closing', 'anonymized')", name: "users_status"

    create_table :account_closures do |t|
      t.references :user, null: false, foreign_key: true
      t.datetime :requested_at, null: false
      t.datetime :erase_at, null: false
      t.datetime :cancelled_at
      t.datetime :completed_at
      t.timestamps
    end
    add_index :account_closures, :user_id, unique: true,
      where: "cancelled_at IS NULL AND completed_at IS NULL", name: "one_pending_account_closure"
    add_index :account_closures, :erase_at, where: "cancelled_at IS NULL AND completed_at IS NULL"
    add_check_constraint :account_closures, "erase_at > requested_at", name: "account_closure_grace_period"
    add_check_constraint :account_closures, "cancelled_at IS NULL OR completed_at IS NULL", name: "account_closure_single_outcome"
  end
end
