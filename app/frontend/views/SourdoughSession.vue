<template>
  <router-link to="/sourdough" class="text-sm text-ink/60 hover:text-accent">&#8592; All sessions</router-link>

  <p v-if="loading" class="mt-8 text-ink/60">Loading...</p>
  <p v-else-if="!session" class="mt-8 text-ink/60">{{ error || 'Session not found.' }}</p>

  <div v-else class="mx-auto mt-4 max-w-2xl">
    <input
      v-model="titleDraft"
      type="text"
      maxlength="200"
      :placeholder="sessionName(session)"
      aria-label="Session name"
      class="w-full rounded-lg border border-transparent bg-transparent font-display text-3xl font-semibold text-ink outline-none placeholder:text-ink/50 hover:border-line focus:border-accent"
      @change="saveTitle"
      @keydown.enter="$event.target.blur()"
    />
    <p class="mt-1 text-sm text-ink/60">
      <span
        class="mr-2 rounded-full px-2 py-0.5 text-[10px] font-semibold uppercase tracking-wide"
        :class="session.ended_at ? 'bg-sage/15 text-ink/70' : 'bg-accent text-white'"
      >{{ session.ended_at ? 'Finished' : 'In progress' }}</span>
      {{ session.ended_at ? 'Took' : 'Running for' }} {{ elapsed }}
    </p>

    <p v-if="error" class="mt-3 text-sm text-accent-dark" role="alert">{{ error }}</p>

    <!-- Start / end -->
    <section class="mt-5 rounded-xl border border-line bg-white p-4">
      <div class="grid gap-3 sm:grid-cols-2">
        <label class="text-sm text-ink/60">
          Started
          <input v-model="startedDraft" type="datetime-local" :class="[ inputClass, 'mt-1 w-full' ]" />
        </label>
        <label v-if="session.ended_at" class="text-sm text-ink/60">
          Ended
          <input v-model="endedDraft" type="datetime-local" :class="[ inputClass, 'mt-1 w-full' ]" />
        </label>
      </div>
      <div class="mt-3 flex flex-wrap gap-2">
        <button v-if="timesChanged" type="button" :class="primaryButton" @click="saveTimes">Save times</button>
        <button v-if="!session.ended_at" type="button" :class="primaryButton" @click="endSession">End session</button>
        <button v-else type="button" :class="secondaryButton" @click="run(sourdough.update(session.id, { ended_at: null }))">
          Reopen session
        </button>
      </div>
    </section>

    <!-- Ingredients -->
    <section class="mt-8">
      <h2 class="font-display text-lg font-semibold text-sage">Ingredients</h2>
      <ul v-if="session.ingredients.length" class="mt-3 divide-y divide-line rounded-xl border border-line bg-white">
        <li v-for="ingredient in session.ingredients" :key="ingredient.id" class="px-4 py-3">
          <form v-if="editingIngredient?.id === ingredient.id" class="flex flex-wrap gap-2" @submit.prevent="saveIngredient">
            <input v-model="editingIngredient.text" type="text" maxlength="200" aria-label="Ingredient" :class="[ inputClass, 'min-w-40 flex-1' ]" />
            <button type="submit" :class="primaryButton" :disabled="!editingIngredient.text.trim()">Save</button>
            <button type="button" :class="secondaryButton" @click="editingIngredient = null">Cancel</button>
          </form>
          <div v-else class="flex items-center gap-3">
            <span class="min-w-0 flex-1 break-words text-ink/85">{{ ingredientText(ingredient) }}</span>
            <button type="button" :class="linkButton" :aria-label="`Edit ${ingredientText(ingredient)}`" @click="editIngredient(ingredient)">Edit</button>
            <button
              type="button"
              :class="linkButton"
              :aria-label="`Remove ${ingredient.name}`"
              @click="run(sourdough.removeIngredient(session.id, ingredient.id))"
            >Remove</button>
          </div>
        </li>
      </ul>
      <form class="mt-3 flex flex-wrap gap-2" @submit.prevent="addIngredient">
        <input v-model="newIngredient" type="text" maxlength="200" placeholder="e.g. 500g strong white flour" aria-label="New ingredient" :class="[ inputClass, 'min-w-40 flex-1' ]" />
        <button type="submit" :class="primaryButton" :disabled="!newIngredient.trim()">Add ingredient</button>
      </form>
    </section>

    <!-- Log -->
    <section class="mt-8">
      <h2 class="font-display text-lg font-semibold text-sage">Log</h2>
      <ol v-if="session.entries.length" class="mt-3 space-y-2">
        <li v-for="entry in session.entries" :key="entry.id" class="rounded-xl border border-line bg-white px-4 py-3">
          <form v-if="editingEntry?.id === entry.id" class="space-y-2" @submit.prevent="saveEntry">
            <input v-model="editingEntry.loggedAt" type="datetime-local" aria-label="Entry time" :class="inputClass" />
            <textarea
              v-model="editingEntry.note"
              rows="3"
              aria-label="Entry text"
              :class="[ inputClass, 'w-full' ]"
              @keydown.enter.exact="submitOnEnter"
            ></textarea>
            <img v-if="editedPhotoUrl" :src="editedPhotoUrl" alt="Photo for this entry" class="max-h-48 rounded-lg border border-line" />
            <PhotoPicker :on-photo="chooseEditedPhoto" :has-photo="!!editedPhotoUrl" @busy="preparingEdit = $event">
              <button v-if="editedPhotoUrl" type="button" :class="secondaryButton" @click="removeEditedPhoto">Remove photo</button>
            </PhotoPicker>
            <div class="flex gap-2">
              <button type="submit" :class="primaryButton" :disabled="!canSaveEntry">Save</button>
              <button type="button" :class="secondaryButton" @click="editingEntry = null">Cancel</button>
            </div>
          </form>
          <template v-else>
            <div class="flex items-center justify-between gap-3">
              <time :datetime="entry.logged_at" class="text-xs font-semibold uppercase tracking-wide text-ink/50">
                {{ formatDateTime(entry.logged_at) }}
              </time>
              <span class="flex gap-3">
                <button type="button" :class="linkButton" aria-label="Edit entry" @click="editEntry(entry)">Edit</button>
                <button type="button" :class="linkButton" aria-label="Delete entry" @click="entryToDelete = entry">Delete</button>
              </span>
            </div>
            <p v-if="entry.note" class="mt-1 whitespace-pre-line break-words text-ink/85">{{ entry.note }}</p>
            <button
              v-if="entry.image_url"
              type="button"
              class="mt-2 block w-fit cursor-pointer"
              @click="viewPhoto(entry.image_url, 'Photo for this log entry')"
            >
              <img :src="entry.image_url" alt="Photo for this log entry" loading="lazy" class="max-h-80 rounded-lg border border-line" />
            </button>
          </template>
        </li>
      </ol>
      <form class="mt-3" @submit.prevent="addEntry">
        <textarea
          v-model="newNote"
          rows="3"
          placeholder="What are you doing? e.g. First set of stretch and folds"
          aria-label="New log entry"
          :class="[ inputClass, 'w-full' ]"
          @keydown.enter.exact="submitOnEnter"
        ></textarea>
        <p v-if="enterSubmits" class="mt-1 text-xs text-ink/50">Enter to add, Shift+Enter for a new line.</p>
        <img v-if="newPhotoUrl" :src="newPhotoUrl" alt="Photo to add" class="mt-2 max-h-48 rounded-lg border border-line" />
        <PhotoPicker class="mt-2" :on-photo="chooseNewPhoto" :has-photo="!!newPhotoFile" @busy="preparingNew = $event">
          <button v-if="newPhotoFile" type="button" :class="secondaryButton" @click="setNewPhoto(null)">Remove photo</button>
        </PhotoPicker>
        <button type="submit" :class="[ primaryButton, 'mt-3 w-full sm:w-auto' ]" :disabled="!canAddEntry">
          {{ addingEntry ? 'Adding...' : 'Add entry' }}
        </button>
      </form>
    </section>

    <!-- Final result -->
    <section ref="finalSection" class="mt-8 scroll-mt-24">
      <h2 class="font-display text-lg font-semibold text-sage">Final result</h2>
      <div class="mt-2 flex flex-wrap items-center gap-x-3">
        <StarRating :model-value="session.rating" @update:model-value="saveRating" />
        <span class="text-sm text-ink/60">
          {{ session.rating ? `${session.rating} out of 5` : 'Not rated yet' }}
        </span>
      </div>
      <textarea
        v-model="notesDraft"
        rows="4"
        placeholder="How does the dough look? Crumb, rise, crust..."
        aria-label="Final notes"
        :class="[ inputClass, 'mt-3 w-full' ]"
      ></textarea>
      <button v-if="notesChanged" type="button" :class="[ primaryButton, 'mt-2' ]" @click="saveNotes">Save notes</button>

      <button
        v-if="session.image_url"
        type="button"
        class="mt-4 block w-full cursor-pointer"
        @click="viewPhoto(session.image_url, 'Photo of the dough')"
      >
        <img :src="session.image_url" alt="Photo of the dough" class="w-full rounded-xl border border-line" />
      </button>
      <PhotoPicker class="mt-3" :on-photo="uploadPhoto" :has-photo="!!session.image_url" busy-text="Uploading...">
        <button v-if="session.image_url" type="button" :class="secondaryButton" @click="run(sourdough.removeImage(session.id))">
          Remove photo
        </button>
      </PhotoPicker>
    </section>

    <div class="mt-10 border-t border-line pt-6">
      <button type="button" :class="linkButton" @click="showDeleteSession = true">Delete this session</button>
    </div>

    <ConfirmDialog
      :open="showDeleteSession"
      title="Delete this session?"
      message="Its ingredients, log, notes and photos will be permanently deleted."
      confirm-label="Delete"
      @confirm="deleteSession"
      @cancel="showDeleteSession = false"
    />
    <ConfirmDialog
      :open="entryToDelete !== null"
      title="Delete this entry?"
      :message="entryToDelete?.note || 'This photo entry will be permanently deleted.'"
      confirm-label="Delete"
      @confirm="deleteEntry"
      @cancel="entryToDelete = null"
    />
    <ImageModal :src="viewedPhoto?.src" :alt="viewedPhoto?.alt" @close="viewedPhoto = null" />
  </div>
</template>

<script setup>
import { ref, computed, watch, onMounted, onUnmounted, nextTick } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { useSourdoughStore } from '../stores/sourdough'
import { sessionName, formatDateTime, formatElapsed, toLocalInput, fromLocalInput } from '../lib/sourdough'
import { formatQuantity } from '../lib/recipeIngredients'
import { usePhotoDraft } from '../lib/usePhotoDraft'
import ConfirmDialog from '../components/ConfirmDialog.vue'
import PhotoPicker from '../components/PhotoPicker.vue'
import StarRating from '../components/StarRating.vue'
import ImageModal from '../components/ImageModal.vue'

const inputClass = 'rounded-lg border border-line bg-white px-3 py-2 text-base text-ink outline-none focus:border-accent focus:ring-2 focus:ring-accent/20'
const primaryButton = 'rounded-full bg-accent px-4 py-2 text-sm font-medium text-white hover:bg-accent-dark transition-colors cursor-pointer disabled:cursor-not-allowed disabled:opacity-50'
const secondaryButton = 'rounded-full border border-line px-4 py-2 text-sm font-medium text-ink hover:border-accent hover:text-accent transition-colors cursor-pointer'
const linkButton = 'text-sm text-ink/50 hover:text-accent transition-colors cursor-pointer'

const route = useRoute()
const router = useRouter()
const sourdough = useSourdoughStore()

const loading = ref(true)
const error = ref(null)
const session = computed(() => sourdough.current)

const titleDraft = ref('')
const startedDraft = ref('')
const endedDraft = ref('')
const notesDraft = ref('')

// Each draft re-seeds only when its own saved value changes, so adding a log
// entry doesn't wipe a half-typed final note.
watch(() => session.value?.title, (value) => { titleDraft.value = value || '' }, { immediate: true })
watch(() => session.value?.started_at, (value) => { startedDraft.value = toLocalInput(value) }, { immediate: true })
watch(() => session.value?.ended_at, (value) => { endedDraft.value = toLocalInput(value) }, { immediate: true })
watch(() => session.value?.final_notes, (value) => { notesDraft.value = value || '' }, { immediate: true })

const startChanged = computed(() => startedDraft.value !== '' && startedDraft.value !== toLocalInput(session.value?.started_at))
const endChanged = computed(() =>
  !!session.value?.ended_at && endedDraft.value !== '' && endedDraft.value !== toLocalInput(session.value.ended_at))
const timesChanged = computed(() => startChanged.value || endChanged.value)
const notesChanged = computed(() => notesDraft.value.trim() !== (session.value?.final_notes || ''))

// Ticks once a minute so "Running for" stays current while the page is open.
const tick = ref(0)
const timer = setInterval(() => { tick.value += 1 }, 60000)
onUnmounted(() => clearInterval(timer))
const elapsed = computed(() => {
  tick.value // eslint-disable-line no-unused-expressions
  return formatElapsed(session.value.started_at, session.value.ended_at)
})

onMounted(async () => {
  const result = await sourdough.fetch(route.params.id)
  if (!result.ok) error.value = result.errors.join(', ')
  loading.value = false
})

// Awaits a store call and surfaces its errors. Returns whether it worked, so
// callers only clear their form on success.
async function run(pending) {
  error.value = null
  const result = await pending
  if (!result.ok) {
    error.value = result.errors.join(', ')
    window.scrollTo({ top: 0, behavior: 'smooth' })
  }
  return result.ok
}

function saveTitle() {
  run(sourdough.update(session.value.id, { title: titleDraft.value }))
}

// Sends only the time that was edited: the inputs are minute-precision, so
// re-sending an untouched one would silently drop its seconds.
function saveTimes() {
  const attributes = {}
  if (startChanged.value) attributes.started_at = fromLocalInput(startedDraft.value)
  if (endChanged.value) attributes.ended_at = fromLocalInput(endedDraft.value)
  run(sourdough.update(session.value.id, attributes))
}

const finalSection = ref(null)

async function endSession() {
  const ok = await run(sourdough.update(session.value.id, { ended_at: new Date().toISOString() }))
  if (!ok) return
  await nextTick()
  finalSection.value?.scrollIntoView({ behavior: 'smooth' })
}

function saveNotes() {
  run(sourdough.update(session.value.id, { final_notes: notesDraft.value }))
}

function saveRating(rating) {
  run(sourdough.update(session.value.id, { rating }))
}

// --- Ingredients ---
const newIngredient = ref('')
const editingIngredient = ref(null)

// One free-text line, stored whole as the name. Ingredients saved with a
// separate quantity/unit (from before the single box, or a restored backup)
// display and edit as the same kind of line.
function ingredientText(ingredient) {
  return [ formatQuantity(ingredient.quantity), ingredient.unit, ingredient.name ].filter(Boolean).join(' ')
}

function ingredientAttributes(text) {
  return { name: text, quantity: null, unit: null }
}

async function addIngredient() {
  const ok = await run(sourdough.addIngredient(session.value.id, ingredientAttributes(newIngredient.value)))
  if (ok) newIngredient.value = ''
}

function editIngredient(ingredient) {
  editingIngredient.value = { id: ingredient.id, text: ingredientText(ingredient) }
}

async function saveIngredient() {
  const { id, text } = editingIngredient.value
  const ok = await run(sourdough.updateIngredient(session.value.id, id, ingredientAttributes(text)))
  if (ok) editingIngredient.value = null
}

// --- Log entries ---
const newNote = ref('')
const addingEntry = ref(false)
const editingEntry = ref(null)
const entryToDelete = ref(null)

// Enter submits on computers only. On touch devices (a coarse primary
// pointer) there's no Shift+Enter, so Return stays a new line and the
// button submits.
const enterSubmits = !window.matchMedia('(pointer: coarse)').matches

// Bound with `.exact`, so Shift+Enter (and other modified Enters) keep the
// textarea's normal new line. An Enter that's only confirming an IME
// composition (predictive/CJK input) is left alone.
function submitOnEnter(event) {
  if (!enterSubmits || event.isComposing) return
  event.preventDefault()
  event.target.form.requestSubmit()
}

// An entry needs text or a photo, and mustn't be sent while its photo is
// still being prepared.
const { file: newPhotoFile, url: newPhotoUrl, set: setNewPhoto } = usePhotoDraft()
const preparingNew = ref(false)
const canAddEntry = computed(() =>
  !!(newNote.value.trim() || newPhotoFile.value) && !preparingNew.value && !addingEntry.value)

function chooseNewPhoto(file) {
  setNewPhoto(file)
}

async function addEntry() {
  // Enter bypasses the disabled button, so the same guard applies here.
  if (!canAddEntry.value) return
  addingEntry.value = true
  const attributes = { note: newNote.value, image: newPhotoFile.value }
  const ok = await run(sourdough.addEntry(session.value.id, attributes))
  addingEntry.value = false
  if (ok) {
    newNote.value = ''
    setNewPhoto(null)
  }
}

const { file: editedPhotoFile, url: editedDraftUrl, set: setEditedPhoto } = usePhotoDraft()
const preparingEdit = ref(false)
const savingEntry = ref(false)
// What the entry will show once saved: a newly chosen photo, else its current one.
const editedPhotoUrl = computed(() =>
  editedDraftUrl.value || (editingEntry.value?.removeImage ? null : editingEntry.value?.imageUrl))
const canSaveEntry = computed(() =>
  !!(editingEntry.value?.note.trim() || editedPhotoUrl.value) && !preparingEdit.value && !savingEntry.value)

function editEntry(entry) {
  const loggedAt = toLocalInput(entry.logged_at)
  setEditedPhoto(null)
  preparingEdit.value = false
  editingEntry.value = {
    id: entry.id,
    note: entry.note,
    loggedAt,
    originalLoggedAt: loggedAt,
    imageUrl: entry.image_url,
    removeImage: false,
  }
}

function chooseEditedPhoto(file) {
  setEditedPhoto(file)
}

function removeEditedPhoto() {
  setEditedPhoto(null)
  editingEntry.value.removeImage = true
}

async function saveEntry() {
  if (!canSaveEntry.value) return
  const { id, note, loggedAt, originalLoggedAt, removeImage } = editingEntry.value
  const attributes = { note }
  if (loggedAt && loggedAt !== originalLoggedAt) attributes.logged_at = fromLocalInput(loggedAt)
  if (editedPhotoFile.value) attributes.image = editedPhotoFile.value
  else if (removeImage) attributes.remove_image = true

  savingEntry.value = true
  const ok = await run(sourdough.updateEntry(session.value.id, id, attributes))
  savingEntry.value = false
  if (ok) editingEntry.value = null
}

function deleteEntry() {
  const { id } = entryToDelete.value
  entryToDelete.value = null
  run(sourdough.removeEntry(session.value.id, id))
}

// --- Viewing a photo ---
const viewedPhoto = ref(null)

function viewPhoto(src, alt) {
  viewedPhoto.value = { src, alt }
}

// --- Final result photo ---
async function uploadPhoto(file) {
  const result = await sourdough.uploadImage(session.value.id, file)
  return result.ok ? null : result.errors.join(', ')
}

async function deleteSession() {
  showDeleteSession.value = false
  if (await run(sourdough.destroy(session.value.id))) router.push('/sourdough')
}

const showDeleteSession = ref(false)
</script>
