require "zip"

# Restores a UserDataExporter .zip into a user's account.
#
# It only ever adds: nothing already there is deleted or overwritten (the one
# exception is the Settings preferences, which are set to the backup's).
# Records already present are skipped, so restoring the same file twice is
# harmless. Each record is imported in its own transaction, so one bad record
# is reported without losing the rest.
#
# The file is untrusted input: only whitelisted attributes are read, ids and
# ownership never come from it, and zip entries are read by name with size
# limits rather than extracted to disk.
class UserDataImporter
  class InvalidFile < StandardError; end

  Result = Struct.new(:imported, :skipped, :errors, keyword_init: true)

  MAX_DATA_BYTES = 50.megabytes
  MAX_IMAGE_BYTES = 15.megabytes
  KINDS = %i[recipes meal_plans shopping_items sourdough_sessions].freeze

  def self.call(path, user:)
    new(path, user).call
  end

  def initialize(path, user)
    @path = path
    @user = user
    @recipe_ids = {} # ref in the file => id in this database
    @result = Result.new(imported: KINDS.index_with(0), skipped: KINDS.index_with(0), errors: [])
  end

  def call
    Zip::File.open(@path) do |zip|
      @zip = zip
      data = read_data

      restore_preferences(data["preferences"])
      restore_each(data, "recipes") { |row| restore_recipe(row) }
      restore_pinned_tags(data["pinned_tags"])
      restore_each(data, "meal_plans") { |row| restore_meal_plan(row) }
      restore_each(data, "shopping_items") { |row| restore_shopping_item(row) }
      restore_each(data, "sourdough_sessions") { |row| restore_sourdough_session(row) }
    end

    @result
  rescue Zip::Error
    raise InvalidFile, "That file isn't a readable .zip"
  end

  private

  def read_data
    json = read_entry("data.json", MAX_DATA_BYTES)
    raise InvalidFile, "That .zip isn't a Plate.it backup (no data.json)" unless json

    data = JSON.parse(json.force_encoding(Encoding::UTF_8))
    unless data.is_a?(Hash) && data["app"] == UserDataExporter::APP
      raise InvalidFile, "That .zip isn't a Plate.it backup"
    end
    unless data["format_version"] == UserDataExporter::FORMAT_VERSION
      raise InvalidFile, "That backup was made by a different version of Plate.it"
    end

    data
  rescue JSON::ParserError
    raise InvalidFile, "The backup's data.json is corrupted"
  end

  # nil if the entry is absent or larger than the limit.
  def read_entry(name, limit)
    entry = @zip.find_entry(name)
    return nil unless entry && entry.size <= limit

    bytes = entry.get_input_stream { |stream| stream.read(limit + 1) }.to_s
    bytes.bytesize <= limit ? bytes : nil
  end

  # `kind` yields :imported or :skipped for each row.
  def restore_each(data, kind)
    Array(data[kind]).each_with_index do |row, index|
      outcome = ActiveRecord::Base.transaction(requires_new: true) { yield row }
      @result[outcome][kind.to_sym] += 1
    rescue StandardError => e
      Rails.logger.warn("Backup restore: #{kind} ##{index + 1} failed: #{e.class}: #{e.message}")
      name = row.is_a?(Hash) ? row.values_at("title", "name", "label", "date").compact.first : nil
      reason = e.is_a?(ActiveRecord::RecordInvalid) ? e.record.errors.full_messages.join(", ") : "invalid data"
      @result.errors << "#{kind.humanize.singularize} #{name || "##{index + 1}"}: #{reason}"
    end
  end

  def restore_preferences(preferences)
    return unless preferences.is_a?(Hash)

    @user.update!(preferences.slice(*UserDataExporter::PREFERENCES).compact)
  rescue ArgumentError, ActiveRecord::ActiveRecordError
    @result.errors << "Settings couldn't be restored"
  end

  def restore_pinned_tags(names)
    Array(names).filter_map { |name| find_tag(name) }.each do |tag|
      @user.tag_pins.find_or_create_by!(tag: tag)
    end
  end

  def restore_recipe(row)
    existing = @user.recipes.find_by(title: row["title"], created_at: parse_time(row["created_at"]))
    if existing
      @recipe_ids[row["ref"]] = existing.id
      return :skipped
    end

    recipe = @user.recipes.create!(
      row.slice("title", "description", "source_url", "image_url", "duration_minutes", "servings",
                "created_at", "updated_at")
    )
    recipe.tags = Array(row["tags"]).filter_map { |name| find_tag(name) }.uniq

    groups = Array(row["ingredient_groups"]).to_h do |group|
      [ group["ref"], recipe.recipe_ingredient_groups.create!(group.slice("name", "position")) ]
    end

    ingredients = Array(row["ingredients"]).to_h do |ri|
      created = recipe.recipe_ingredients.create!(
        **ri.slice("quantity", "unit", "preparation", "position").symbolize_keys,
        ingredient: Ingredient.find_or_create_by!(name: ri["name"]),
        recipe_ingredient_group: groups[ri["group_ref"]]
      )
      [ ri["ref"], created ]
    end

    Array(row["instructions"]).each do |step|
      instruction = recipe.instructions.create!(
        **step.slice("step_number", "description", "duration_minutes", "image_url").symbolize_keys,
        recipe_ingredient_group: groups[step["group_ref"]]
      )
      Array(step["ingredient_refs"]).filter_map { |ref| ingredients[ref] }.each do |ri|
        instruction.instruction_ingredients.create!(recipe_ingredient: ri)
      end
    end

    attach_image(recipe, row["image"], recipe.title)
    @recipe_ids[row["ref"]] = recipe.id
    :imported
  end

  def restore_meal_plan(row)
    recipe_id = @recipe_ids[row["recipe_ref"]]
    attributes = {
      date: Date.iso8601(row["date"]),
      meal_type: row["meal_type"],
      label: row["label"].presence,
      recipe_id: recipe_id
    }
    return :skipped if @user.meal_plans.exists?(attributes)

    @user.meal_plans.create!(attributes.merge(row.slice("position", "created_at", "updated_at").symbolize_keys))
    :imported
  end

  def restore_shopping_item(row)
    return :skipped if @user.shopping_items.exists?(name: row["name"], created_at: parse_time(row["created_at"]))

    @user.shopping_items.create!(row.slice("name", "quantity", "unit", "checked", "created_at", "updated_at"))
    :imported
  end

  def restore_sourdough_session(row)
    return :skipped if @user.sourdough_sessions.exists?(created_at: parse_time(row["created_at"]))

    session = @user.sourdough_sessions.create!(
      row.slice("title", "started_at", "ended_at", "final_notes", "rating", "created_at", "updated_at")
    )
    Array(row["entries"]).each { |entry| restore_sourdough_entry(session, entry) }
    Array(row["ingredients"]).each do |ingredient|
      session.ingredients.create!(ingredient.slice("name", "quantity", "unit", "created_at", "updated_at"))
    end

    attach_image(session, row["image"], "sourdough session")
    :imported
  end

  def restore_sourdough_entry(session, row)
    entry = session.entries.build(row.slice("note", "logged_at", "created_at", "updated_at"))
    attach_image(entry, row["image"], "sourdough log entry")
    # An entry that was only a photo has nothing left if the photo is lost;
    # that has been reported, so don't fail the whole session over it.
    return session.entries.delete(entry) if row["image"] && entry.note.blank? && !entry.image.attached?

    entry.save!
  end

  # A bad or missing photo is reported, but the record it belongs to is kept.
  def attach_image(record, reference, name)
    return unless reference.is_a?(Hash)

    path = reference["path"].to_s
    bytes = path.start_with?("images/") ? read_entry(path, MAX_IMAGE_BYTES) : nil
    # Judged by the file's actual contents, not anything the backup claims.
    content_type = bytes && Marcel::MimeType.for(StringIO.new(bytes))

    unless Recipe::ALLOWED_IMAGE_CONTENT_TYPES.include?(content_type)
      @result.errors << "Photo for #{name} couldn't be restored"
      return
    end

    blob = ActiveStorage::Blob.create_and_upload!(
      io: StringIO.new(bytes),
      filename: reference["filename"].presence || File.basename(path),
      content_type: content_type
    )
    record.image.attach(blob)
  end

  def find_tag(name)
    normalized = name.to_s.strip.downcase
    Tag.find_or_create_by!(name: normalized) if normalized.present?
  end

  def parse_time(value)
    Time.iso8601(value.to_s)
  rescue ArgumentError
    nil
  end
end
