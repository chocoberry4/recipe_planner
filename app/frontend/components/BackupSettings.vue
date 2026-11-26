<template>
  <section class="mt-8 border-t border-line pt-6">
    <h2 class="font-display text-lg font-semibold text-sage">Backup and restore</h2>
    <p class="mt-1 text-sm text-ink/60">
      Download your recipes, tags, planner, shopping list, sourdough journal, settings and uploaded photos as one
      .zip file. Keep a copy somewhere other than the server.
    </p>
    <p class="mt-1 text-sm text-ink/60">
      Pictures added by pasting a web address are saved as the address only.
    </p>

    <div class="mt-4 flex flex-wrap gap-2">
      <a href="/api/v1/data_backup" download :class="buttonClass">Download backup</a>
      <label :class="[ buttonClass, restoring ? 'pointer-events-none opacity-50' : '' ]">
        Restore from backup
        <input type="file" accept=".zip,application/zip" class="sr-only" :disabled="restoring" @change="restore" />
      </label>
    </div>
    <p class="mt-2 text-sm text-ink/60">
      Restoring adds anything that's missing and skips what you already have. Nothing is deleted; your settings
      are set back to the backup's.
    </p>

    <p v-if="restoring" class="mt-3 text-sm text-ink/60" role="status">Restoring... keep this page open.</p>
    <p v-if="error" class="mt-3 text-sm text-accent-dark" role="alert">{{ error }}</p>

    <div v-if="summary" class="mt-3 rounded-xl border border-line bg-white p-4 text-sm text-ink/80" role="status">
      <p class="font-semibold text-ink">Restore finished</p>
      <ul class="mt-2 space-y-1">
        <li v-for="row in summaryRows" :key="row.key">
          {{ row.label }}: {{ row.imported }} added<template v-if="row.skipped">, {{ row.skipped }} already there</template>
        </li>
      </ul>
      <template v-if="summary.errors.length">
        <p class="mt-3 font-semibold text-accent-dark">Problems ({{ summary.errors.length }})</p>
        <ul class="mt-1 list-disc space-y-1 pl-5">
          <li v-for="(message, i) in summary.errors" :key="i">{{ message }}</li>
        </ul>
      </template>
    </div>
  </section>
</template>

<script setup>
import { ref, computed } from 'vue'
import { useAuthStore } from '../stores/auth'
import { csrfToken } from '../lib/csrf'

const emit = defineEmits([ 'restored' ])
const auth = useAuthStore()

const buttonClass = 'rounded-full border border-line bg-white px-4 py-2 text-sm font-medium text-ink hover:border-accent hover:text-accent transition-colors cursor-pointer'
const KINDS = [
  { key: 'recipes', label: 'Recipes' },
  { key: 'meal_plans', label: 'Planner entries' },
  { key: 'shopping_items', label: 'Shopping list items' },
  { key: 'sourdough_sessions', label: 'Sourdough sessions' },
]

const restoring = ref(false)
const error = ref(null)
const summary = ref(null)

const summaryRows = computed(() =>
  KINDS.map(({ key, label }) => ({ key, label, imported: summary.value.imported[key], skipped: summary.value.skipped[key] }))
)

async function restore(event) {
  const input = event.target
  const file = input.files?.[0]
  input.value = '' // so choosing the same file again still fires `change`
  if (!file) return

  restoring.value = true
  error.value = null
  summary.value = null

  const form = new FormData()
  form.append('file', file)

  try {
    const response = await fetch('/api/v1/data_backup', {
      method: 'POST',
      credentials: 'include',
      headers: { 'X-CSRF-Token': csrfToken() },
      body: form,
    })
    const body = await response.json().catch(() => ({}))

    if (response.ok) {
      summary.value = body
      auth.updateUser(body.user)
      emit('restored')
    } else {
      error.value = (body.errors || [ body.error || 'Restore failed' ]).join(', ')
    }
  } catch {
    // The server may still have finished; restoring again is safe.
    error.value = 'The connection dropped. Run the restore again - anything already restored will be skipped.'
  } finally {
    restoring.value = false
  }
}
</script>
