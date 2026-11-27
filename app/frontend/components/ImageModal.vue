<!-- A photo shown large over the page. Closes on the close button, a tap
     outside the photo, or Escape. Open whenever \`src\` is set. -->
<template>
  <Teleport to="body">
    <div
      v-if="src"
      class="fixed inset-0 z-50 flex items-center justify-center bg-black/85 px-4 py-16"
      role="dialog"
      aria-modal="true"
      :aria-label="alt"
      @click.self="$emit('close')"
    >
      <img :src="src" :alt="alt" class="max-h-full max-w-full rounded-lg object-contain" />
      <!-- The only control, so Tab is held here rather than reaching the page behind. -->
      <button
        ref="closeButton"
        type="button"
        aria-label="Close photo"
        class="absolute right-3 top-3 flex h-11 w-11 cursor-pointer items-center justify-center rounded-full bg-white/15 text-white transition-colors hover:bg-white/30"
        @click="$emit('close')"
        @keydown.tab.prevent
      >
        <svg viewBox="0 0 24 24" class="h-6 w-6" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" aria-hidden="true">
          <path d="M6 6l12 12M18 6L6 18" />
        </svg>
      </button>
    </div>
  </Teleport>
</template>

<script setup>
import { ref, watch, nextTick, onUnmounted } from 'vue'

const props = defineProps({
  src: { type: String, default: null },
  alt: { type: String, default: 'Photo' },
})
const emit = defineEmits([ 'close' ])

const closeButton = ref(null)
let opener = null

// On the window, so Escape works even if focus has left the close button.
function onKeydown(event) {
  if (event.key === 'Escape') emit('close')
}

// Undoes everything opening did.
function release() {
  window.removeEventListener('keydown', onKeydown)
  document.body.style.overflow = ''
  opener?.focus({ preventScroll: true })
  opener = null
}

watch(() => !!props.src, async (open) => {
  if (!open) return release()

  opener = document.activeElement
  window.addEventListener('keydown', onKeydown)
  document.body.style.overflow = 'hidden' // stop the page scrolling behind
  await nextTick()
  closeButton.value?.focus()
})

onUnmounted(() => {
  if (props.src) release()
})
</script>
