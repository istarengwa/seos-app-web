class CreateStudioSectionTemplates < ActiveRecord::Migration[8.1]
  def change
    create_table :studio_section_templates do |t|
      t.references :author, null: false, foreign_key: { to_table: :users }
      t.string :name, null: false
      t.string :name_key, null: false
      t.string :description, null: false, default: ""
      t.string :feature
      t.json :document, null: false, default: {}
      t.integer :lock_version, null: false, default: 0
      t.datetime :archived_at
      t.timestamps
    end
    add_index :studio_section_templates, :name_key, unique: true, where: "archived_at IS NULL", name: "index_active_studio_templates_on_name"
    add_check_constraint :studio_section_templates, "length(name) BETWEEN 1 AND 100", name: "studio_section_template_name_length"
  end
end
