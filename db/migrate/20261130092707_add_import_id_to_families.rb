class AddImportIdToFamilies < ActiveRecord::Migration[8.1]
  def change
    add_column :families, :import_id, :string
    add_index :families, :import_id, unique: true
  end
end
