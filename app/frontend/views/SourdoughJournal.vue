<template>
  <div class="flex flex-wrap items-center justify-between gap-3">
    <h1 class="font-display text-3xl font-semibold text-ink">Sourdough journal</h1>
    <button
      v-if="enabled"
      type="button"
      class="rounded-full bg-accent px-4 py-2 text-sm font-medium text-white hover:bg-accent-dark transition-colors cursor-pointer disabled:opacity-50"
      :disabled="starting"
      @click="startSession"
    >
      Start new session
    </button>
  </div>

  <p v-if="!enabled" class="mt-8 text-ink/60">
    The sourdough journal is switched off.
    <router-link to="/settings" class="text-accent hover:underline">Turn it on in Settings</router-link>.
  </p>
  <template v-else>
    <p v-if="error" class="mt-4 text-sm text-accent-dark" role="alert">{{ error }}</p>
    <p v-if="loading" class="mt-8 text-ink/60">Loading...</p>
    <p v-else-if="!sourdough.sessions.length" class="mt-8 text-ink/60">
      No sessions yet. Start one when you begin your next bake.
    </p>

    <ul v-else class="mt-6 space-y-3">
      <li v-for="session in sourdough.sessions" :key="session.id">
        <router-link
          :to="`/sourdough/${session.id}`"
          class="flex items-center gap-4 rounded-xl border border-line bg-white p-4 transition-colors hover:border-accent"
        >
          <img
            v-if="session.image_url"
            :src="session.image_url"
            alt=""
            class="h-16 w-16 shrink-0 rounded-lg object-cover"
          />
          <div class="min-w-0 flex-1">
            <div class="flex flex-wrap items-center gap-2">
              <p class="truncate font-display text-lg font-semibold text-ink">{{ sessionName(session) }}</p>
              <span
                v-if="!session.ended_at"
                class="rounded-full bg-accent px-2 py-0.5 text-[10px] font-semibold uppercase tracking-wide text-white"
              >In progress</span>
            </div>
            <p class="text-sm text-ink/60">
              {{ formatDateTime(session.started_at) }}
              <template v-if="session.ended_at"> to {{ formatDateTime(session.ended_at) }}</template>
            </p>
            <StarRating v-if="session.rating" :model-value="session.rating" readonly class="mt-1" />
            <p v-if="session.final_notes" class="mt-1 truncate text-sm text-ink/70">{{ session.final_notes }}</p>
          </div>
        </router-link>
      </li>
    </ul>
  </template>
</template>

<script setup>
import { ref, computed, onMounted } from 'vue'
import { useRouter } from 'vue-router'
import { useAuthStore } from '../stores/auth'
import { useSourdoughStore } from '../stores/sourdough'
import { sessionName, formatDateTime } from '../lib/sourdough'
import StarRating from '../components/StarRating.vue'

const router = useRouter()
const auth = useAuthStore()
const sourdough = useSourdoughStore()

const enabled = computed(() => !!auth.user?.sourdough_journal_enabled)
const loading = ref(true)
const starting = ref(false)
const error = ref(null)

onMounted(async () => {
  if (!enabled.value) return
  const result = await sourdough.fetchAll()
  if (!result.ok) error.value = result.errors.join(', ')
  loading.value = false
})

async function startSession() {
  starting.value = true
  error.value = null
  const result = await sourdough.start()
  starting.value = false
  if (result.ok) router.push(`/sourdough/${result.data.id}`)
  else error.value = result.errors.join(', ')
}
</script>
