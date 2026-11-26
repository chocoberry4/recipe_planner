<!-- "Take photo" and "Choose from library" buttons. The chosen photo is resized
     and handed to `onPhoto`, which may return an error message to show here. -->
<template>
  <div>
    <div class="flex flex-wrap gap-2">
      <!-- `capture` opens the camera directly on phones; the second input offers the photo library. -->
      <label :class="[ buttonClass, busy ? 'pointer-events-none opacity-50' : '' ]">
        Take photo
        <input type="file" accept="image/*" capture="environment" class="sr-only" @change="pick" />
      </label>
      <label :class="[ buttonClass, busy ? 'pointer-events-none opacity-50' : '' ]">
        {{ hasPhoto ? 'Replace from library' : 'Choose from library' }}
        <input type="file" accept="image/*" class="sr-only" @change="pick" />
      </label>
      <slot />
      <span v-if="busy" class="self-center text-sm text-ink/60" role="status">{{ busyText }}</span>
    </div>
    <!-- Shown here because the page's top error can be far out of view. -->
    <p v-if="error" class="mt-2 text-sm text-accent-dark" role="alert">{{ error }}</p>
  </div>
</template>

<script setup>
import { ref } from 'vue'
import { resizeImage } from '../lib/resizeImage'

const props = defineProps({
  onPhoto: { type: Function, required: true },
  hasPhoto: { type: Boolean, default: false },
  busyText: { type: String, default: 'Preparing photo...' },
})
const emit = defineEmits([ 'busy' ])

const buttonClass = 'rounded-full border border-line px-4 py-2 text-sm font-medium text-ink hover:border-accent hover:text-accent transition-colors cursor-pointer'

const busy = ref(false)
const error = ref(null)

function setBusy(value) {
  busy.value = value
  emit('busy', value)
}

async function pick(event) {
  const input = event.target
  const file = input.files?.[0]
  error.value = null
  if (!file) {
    error.value = 'No photo was received. Please try again.'
    return
  }

  setBusy(true)
  try {
    error.value = await props.onPhoto(await resizeImage(file)) || null
  } catch (e) {
    error.value = `Couldn't read that photo (${e.message || e.name}). Please try again.`
  } finally {
    setBusy(false)
    // Cleared only once the photo has been read, so picking the same file again
    // still fires `change`.
    input.value = ''
  }
}
</script>
