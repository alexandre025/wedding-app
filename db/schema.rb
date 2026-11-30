# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_11_30_092708) do
  create_table "families", force: :cascade do |t|
    t.string "name", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "song"
    t.string "import_id"
    t.index ["import_id"], name: "index_families_on_import_id", unique: true
  end

  create_table "family_members", force: :cascade do |t|
    t.bigint "family_id", null: false
    t.string "first_name", null: false
    t.string "email"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "age_group", default: "adult", null: false
    t.boolean "attends"
    t.boolean "no_alcohol", default: false, null: false
    t.boolean "attends_brunch", default: false, null: false
    t.boolean "attends_run", default: false, null: false
    t.text "allergies"
    t.boolean "vegetarian", default: false, null: false
    t.index ["email"], name: "index_family_members_on_email", unique: true
    t.index ["family_id"], name: "index_family_members_on_family_id"
  end

  create_table "imports", force: :cascade do |t|
    t.json "report", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end
end
