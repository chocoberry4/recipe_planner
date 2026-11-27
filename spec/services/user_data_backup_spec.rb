require "rails_helper"

RSpec.describe "User data export and import" do
  # A real (1x1) PNG: the importer checks the file's contents, not its name.
  PNG = Base64.decode64(
    "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhWMn1QAAAABJRU5ErkJggg=="
  ).freeze

  # A directory per example, so files can't be garbage-collected mid-test the
  # way an unreferenced Tempfile can.
  around do |example|
    Dir.mktmpdir do |dir|
      @dir = dir
      example.run
    end
  end

  def write_file(bytes)
    path = File.join(@dir, "#{SecureRandom.hex(8)}.zip")
    File.binwrite(path, bytes)
    path
  end

  def export_to_file(user)
    write_file(UserDataExporter.call(user))
  end

  def zip_with(entries)
    buffer = Zip::OutputStream.write_buffer do |zip|
      entries.each do |name, content|
        zip.put_next_entry(name)
        zip.write(content)
      end
    end
    write_file(buffer.string)
  end

  def backup_json(extra)
    JSON.generate({ app: "plate.it", format_version: 1 }.merge(extra))
  end

  def attach_png(record)
    record.image.attach(io: StringIO.new(PNG), filename: "photo.png", content_type: "image/png")
  end

  def seed(user)
    user.update!(home_view: :monthly, show_snack: false, sourdough_journal_enabled: true)

    recipe = create(:recipe, user: user, title: "Pie", servings: 4, duration_minutes: 35,
                             source_url: "https://example.com/pie", created_at: 3.days.ago)
    group = recipe.recipe_ingredient_groups.create!(name: "Filling", position: 1)
    leek = create(:recipe_ingredient, recipe: recipe, ingredient: create(:ingredient, name: "leek"),
                                      quantity: BigDecimal("1.5"), unit: nil, preparation: "sliced",
                                      recipe_ingredient_group: group)
    step = create(:instruction, recipe: recipe, step_number: 1, description: "Slice the leek",
                                image_url: "https://example.com/s.jpg", recipe_ingredient_group: group)
    step.instruction_ingredients.create!(recipe_ingredient: leek)
    recipe.tags << create(:tag, name: "dinner")
    attach_png(recipe)
    user.tag_pins.create!(tag: recipe.tags.first)

    create(:meal_plan, user: user, recipe: recipe, date: Date.new(2026, 11, 20), meal_type: "dinner")
    user.meal_plans.create!(label: "Leftovers", date: Date.new(2026, 11, 21), meal_type: "lunch")
    create(:shopping_item, user: user, name: "milk", quantity: 2, unit: "l", checked: true)

    session = create(:sourdough_session, user: user, title: "Weekend loaf", started_at: 2.days.ago,
                                         ended_at: 1.day.ago, final_notes: "Open crumb", rating: 4)
    create(:sourdough_entry, sourdough_session: session, note: "Autolyse", logged_at: 2.days.ago)
    photo_only = session.entries.build(note: "", logged_at: 1.day.ago)
    attach_png(photo_only)
    photo_only.save!
    create(:sourdough_ingredient, sourdough_session: session)
    attach_png(session)
    recipe.reload
  end

  # Everything meaningful, with database ids stripped, so two accounts compare.
  def snapshot(user)
    zip = Zip::File.open_buffer(StringIO.new(UserDataExporter.call(user.reload)))
    data = JSON.parse(zip.find_entry("data.json").get_input_stream.read)
    data.delete("exported_at")
    recipe_titles = data["recipes"].to_h { |r| [ r["ref"], r["title"] ] }
    data["meal_plans"].each { |p| p["recipe_ref"] = recipe_titles[p["recipe_ref"]] }
    data["recipes"].each do |recipe|
      groups = recipe["ingredient_groups"].to_h { |g| [ g.delete("ref"), g["name"] ] }
      names = recipe["ingredients"].to_h { |i| [ i.delete("ref"), i["name"] ] }
      recipe["ingredients"].each { |i| i["group_ref"] = groups[i["group_ref"]] }
      recipe["instructions"].each do |s|
        s["group_ref"] = groups[s["group_ref"]]
        s["ingredient_refs"] = s["ingredient_refs"].map { |ref| names[ref] }
      end
      recipe.delete("ref")
    end
    entries = data["sourdough_sessions"].flat_map { |s| s["entries"] }
    (data["recipes"] + data["sourdough_sessions"] + entries).each do |record|
      record["image"] &&= record["image"]["filename"]
      record.delete("updated_at") # photo processing touches the record afterwards
    end
    data
  end

  let(:source) { create(:user) }

  it "restores everything into an empty account" do
    seed(source)
    path = export_to_file(source)
    target = create(:user)

    result = UserDataImporter.call(path, user: target)

    expect(result.errors).to eq([])
    expect(result.imported).to eq(recipes: 1, meal_plans: 2, shopping_items: 1, sourdough_sessions: 1)
    expect(snapshot(target)).to eq(snapshot(source))
    expect(target.recipes.first.image.download.bytesize).to eq(PNG.bytesize)
    expect(target.sourdough_sessions.first.image.download.bytesize).to eq(PNG.bytesize)
    photo_only = target.sourdough_sessions.first.entries.find_by!(note: "")
    expect(photo_only.image.download.bytesize).to eq(PNG.bytesize)
  end

  it "keeps the rest of a session when a photo-only entry's photo is unusable" do
    path = zip_with("data.json" => backup_json(sourdough_sessions: [ {
      started_at: Time.current.iso8601(6), created_at: Time.current.iso8601(6),
      entries: [
        { note: "", logged_at: Time.current.iso8601(6), image: { path: "images/gone.jpg" } },
        { note: "Folded", logged_at: Time.current.iso8601(6) }
      ]
    } ]))

    result = UserDataImporter.call(path, user: source)

    expect(result.imported[:sourdough_sessions]).to eq(1)
    expect(source.sourdough_sessions.first.entries.pluck(:note)).to eq([ "Folded" ])
    expect(result.errors).to eq([ "Photo for sourdough log entry couldn't be restored" ])
  end

  it "brings back records that were lost, and skips the ones still there" do
    recipe = seed(source)
    path = export_to_file(source)
    before = snapshot(source)

    source.meal_plans.destroy_all
    recipe.image.purge
    recipe.destroy!
    source.sourdough_sessions.destroy_all

    result = UserDataImporter.call(path, user: source)

    expect(result.errors).to eq([])
    expect(result.imported).to eq(recipes: 1, meal_plans: 2, shopping_items: 0, sourdough_sessions: 1)
    expect(result.skipped[:shopping_items]).to eq(1)
    expect(snapshot(source)).to eq(before)
  end

  it "does nothing when the same backup is restored twice" do
    seed(source)
    path = export_to_file(source)
    target = create(:user)
    UserDataImporter.call(path, user: target)

    result = UserDataImporter.call(path, user: target)

    expect(result.imported.values).to all(eq(0))
    expect(result.skipped).to eq(recipes: 1, meal_plans: 2, shopping_items: 1, sourdough_sessions: 1)
    expect(target.recipes.count).to eq(1)
    expect(target.meal_plans.count).to eq(2)
  end

  it "never exports another user's data" do
    seed(create(:user))

    data = snapshot(source)

    expect(data.values_at("recipes", "meal_plans", "shopping_items", "sourdough_sessions", "pinned_tags"))
      .to all(eq([]))
    expect(data.to_s).not_to include(source.email, source.password_digest)
  end

  it "reports a bad record and still imports the good ones" do
    path = zip_with("data.json" => backup_json(shopping_items: [ { name: "" }, { name: "eggs" } ]))

    result = UserDataImporter.call(path, user: source)

    expect(result.imported[:shopping_items]).to eq(1)
    expect(result.errors.size).to eq(1)
    expect(source.shopping_items.pluck(:name)).to eq([ "eggs" ])
  end

  it "ignores ownership and ids supplied by the file" do
    victim = create(:user)
    path = zip_with("data.json" => backup_json(
      shopping_items: [ { name: "eggs", user_id: victim.id, id: 999_999 } ]
    ))

    UserDataImporter.call(path, user: source)

    expect(victim.shopping_items.count).to eq(0)
    expect(source.shopping_items.first.id).not_to eq(999_999)
  end

  it "keeps the record but refuses a photo that isn't really an image" do
    path = zip_with(
      "images/x.png" => "<script>alert(1)</script>",
      "data.json" => backup_json(recipes: [ {
        ref: 1, title: "Soup", description: "d", created_at: Time.current.iso8601(6),
        image: { path: "images/x.png", filename: "x.png" }
      } ])
    )

    result = UserDataImporter.call(path, user: source)

    expect(source.recipes.first.image).not_to be_attached
    expect(result.errors).to eq([ "Photo for Soup couldn't be restored" ])
  end

  it "rejects files that aren't Plate.it backups" do
    not_zip = write_file("hello")

    [
      not_zip,
      zip_with("other.txt" => "hi"),
      zip_with("data.json" => "{nope"),
      zip_with("data.json" => JSON.generate(app: "something-else")),
      zip_with("data.json" => JSON.generate(app: "plate.it", format_version: 99))
    ].each do |path|
      expect { UserDataImporter.call(path, user: source) }.to raise_error(UserDataImporter::InvalidFile)
    end
  end

  describe "requests", type: :request do
    def log_in_as(user)
      post "/api/v1/login", params: { user: { email: user.email, password: "password123" } }
    end

    it "requires login for both directions" do
      get "/api/v1/data_backup"
      expect(response).to have_http_status(:unauthorized)

      post "/api/v1/data_backup"
      expect(response).to have_http_status(:unauthorized)
    end

    it "downloads a zip and restores it through the API" do
      seed(source)
      log_in_as(source)

      get "/api/v1/data_backup"

      expect(response).to have_http_status(:ok)
      expect(response.headers["Content-Disposition"]).to include("attachment", "plate-it-backup-")
      path = write_file(response.body)

      target = create(:user)
      log_in_as(target)
      post "/api/v1/data_backup", params: { file: Rack::Test::UploadedFile.new(path, "application/zip") }

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body["imported"]["recipes"]).to eq(1)
      expect(response.parsed_body["user"]["sourdough_journal_enabled"]).to be(true)
      expect(target.recipes.count).to eq(1)
    end

    it "explains why a wrong file was refused" do
      log_in_as(source)
      path = zip_with("other.txt" => "hi")

      post "/api/v1/data_backup", params: { file: Rack::Test::UploadedFile.new(path, "application/zip") }

      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.parsed_body["errors"].first).to include("no data.json")
    end
  end
end
