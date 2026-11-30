class CreateImports < ActiveRecord::Migration[8.1]
  def change
    create_table :imports do |t|
      t.json :report, null: false

      t.timestamps
    end
  end
end
