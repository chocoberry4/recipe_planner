require "zip"

# Packs everything one user owns into a .zip for safekeeping: data.json plus
# the uploaded photos under images/. UserDataImporter reads it back.
#
# Deliberately excluded: the account's email/password, Tandoor import job
# records (progress logs, not user data), and the unused legacy
# shopping_lists/pantry_items tables.
class UserDataExporter
  APP = "plate.it"
  FORMAT_VERSION = 1
  PREFERENCES = %w[
    show_breakfast show_lunch show_dinner show_snack home_view
    tandoor_import_enabled sourdough_journal_enabled
  ].freeze

  def self.call(user)
    new(user).call
  end

  def initialize(user)
    @user = user
    @images = {}
    @warnings = []
  end

  # Returns the zip's bytes.
  def call
    data = build_data

    buffer = Zip::OutputStream.write_buffer do |zip|
      @images.each do |path, bytes|
        zip.put_next_entry(path)
        zip.write(bytes)
      end
      zip.put_next_entry("data.json")
      zip.write(JSON.pretty_generate(data))
    end

    buffer.string
  end

  private

  def build_data
    data = {
      app: APP,
      format_version: FORMAT_VERSION,
      exported_at: Time.current.iso8601,
      preferences: @user.attributes.slice(*PREFERENCES),
      pinned_tags: @user.pinned_tags.map(&:name).sort,
      recipes: recipes,
      meal_plans: meal_plans,
      shopping_items: shopping_items,
      sourdough_sessions: sourdough_sessions
    }
    data.merge(warnings: @warnings)
  end

  # `ref` values are the current database ids, used only to link records to
  # each other inside this file - the importer assigns fresh ids.
  def recipes
    scope = @user.recipes.includes(
      :tags, :recipe_ingredient_groups, { recipe_ingredients: :ingredient },
      { instructions: :instruction_ingredients }, { image_attachment: :blob }
    )

    scope.order(:id).map do |recipe|
      {
        ref: recipe.id,
        title: recipe.title,
        description: recipe.description,
        source_url: recipe.source_url,
        image_url: recipe.image_url,
        duration_minutes: recipe.duration_minutes,
        servings: recipe.servings,
        **timestamps(recipe),
        tags: recipe.tags.map(&:name).sort,
        image: image_reference(recipe.image, "recipe-#{recipe.id}"),
        ingredient_groups: recipe.recipe_ingredient_groups.sort_by(&:id).map do |group|
          { ref: group.id, name: group.name, position: group.position }
        end,
        ingredients: recipe.recipe_ingredients.sort_by(&:id).map do |ri|
          {
            ref: ri.id,
            name: ri.ingredient.name,
            quantity: decimal(ri.quantity),
            unit: ri.unit,
            preparation: ri.preparation,
            position: ri.position,
            group_ref: ri.recipe_ingredient_group_id
          }
        end,
        instructions: recipe.instructions.sort_by(&:id).map do |step|
          {
            step_number: step.step_number,
            description: step.description,
            duration_minutes: step.duration_minutes,
            image_url: step.image_url,
            group_ref: step.recipe_ingredient_group_id,
            ingredient_refs: step.instruction_ingredients.sort_by(&:id).map(&:recipe_ingredient_id)
          }
        end
      }
    end
  end

  def meal_plans
    @user.meal_plans.order(:id).map do |plan|
      {
        date: plan.date.iso8601,
        meal_type: plan.meal_type,
        position: plan.position,
        label: plan.label,
        recipe_ref: plan.recipe_id,
        **timestamps(plan)
      }
    end
  end

  def shopping_items
    @user.shopping_items.order(:id).map do |item|
      { name: item.name, quantity: decimal(item.quantity), unit: item.unit, checked: item.checked, **timestamps(item) }
    end
  end

  def sourdough_sessions
    scope = @user.sourdough_sessions.includes(
      { entries: { image_attachment: :blob } }, :ingredients, { image_attachment: :blob }
    )

    scope.order(:id).map do |session|
      {
        title: session.title,
        started_at: time(session.started_at),
        ended_at: time(session.ended_at),
        final_notes: session.final_notes,
        rating: session.rating,
        **timestamps(session),
        image: image_reference(session.image, "sourdough-#{session.id}"),
        entries: session.entries.sort_by(&:id).map do |entry|
          {
            note: entry.note,
            logged_at: time(entry.logged_at),
            **timestamps(entry),
            image: image_reference(entry.image, "sourdough-entry-#{entry.id}")
          }
        end,
        ingredients: session.ingredients.sort_by(&:id).map do |ingredient|
          {
            name: ingredient.name,
            quantity: decimal(ingredient.quantity),
            unit: ingredient.unit,
            **timestamps(ingredient)
          }
        end
      }
    end
  end

  # A photo missing from storage mustn't stop the rest being backed up.
  def image_reference(attachment, basename)
    return nil unless attachment.attached?

    path = "images/#{basename}#{attachment.filename.extension_with_delimiter}"
    @images[path] = attachment.download
    { path: path, filename: attachment.filename.to_s }
  rescue ActiveStorage::FileNotFoundError
    @warnings << "A photo (#{basename}) was missing from storage and isn't in this backup."
    nil
  end

  def timestamps(record)
    { created_at: time(record.created_at), updated_at: time(record.updated_at) }
  end

  # Microsecond precision: the importer recognises already-present records by
  # matching created_at exactly.
  def time(value)
    value&.utc&.iso8601(6)
  end

  def decimal(value)
    value&.to_s("F")
  end
end
