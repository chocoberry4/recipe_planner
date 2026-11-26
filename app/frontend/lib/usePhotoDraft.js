import { shallowRef, ref, onUnmounted } from 'vue'

// A photo chosen but not yet saved, with a preview URL that is released when
// the photo changes or the page goes away.
export function usePhotoDraft() {
  const file = shallowRef(null)
  const url = ref(null)

  function set(next) {
    if (url.value) URL.revokeObjectURL(url.value)
    file.value = next
    url.value = next ? URL.createObjectURL(next) : null
  }

  onUnmounted(() => set(null))

  return { file, url, set }
}
